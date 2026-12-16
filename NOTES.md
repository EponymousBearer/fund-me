# Notes 04: Fund Me (Crowdfunding + Chainlink Oracle)

> Practical project: `04-fund-me/src/FundMe.sol` + `src/PriceConverter.sol`
> Tests: `forge test` (23 tests, 2 fuzz). Code walkthrough isi file ke aakhir mein hai.

**FundMe** ek saada crowdfunding contract hai. Log is mein ETH bhejte hain (kam az kam **$5** ke barabar), aur sirf **owner** saara paisa nikal sakta hai. Mushkil yeh hai ke contract mein ETH aata hai, magar shart **USD** mein hai. ETH ki USD price contract khud nahi jaan sakta, is liye hum **Chainlink oracle** se price lete hain.

---

## 1. Misaal (analogy)

Socho masjid ki **chanda box** hai, jis pe likha hai: "Kam az kam 1000 rupay ka chanda dein". Log **dollars** mein paisa daal rahe hain.
- Box (contract) ko khud nahi pata ke aaj 1 dollar kitne rupay ka hai.
- Is liye box ke saath ek **money changer** (Chainlink oracle) baitha hai jo har waqt taaza rate batata hai.
- Box har chanda check karta hai: "dollars × aaj ka rate ≥ 1000 rupay?" Kam ho to chanda wapas (revert).
- Box ki chaabi sirf **imam sahib** (owner) ke paas hai. Woh box khol kar saara paisa le jate hain (`withdraw`), aur register saaf kar dete hain.

---

## 2. Oracle kya hai aur kyun chahiye? ⭐⭐

| Sawal | Jawab |
|---|---|
| Contract internet se price kyun nahi le sakta? | Blockchain **deterministic** hai: har node ko same transaction chala kar **same result** milna chahiye. Agar har node apni API call kare to jawab alag aa sakte hain aur consensus toot jayega. |
| Oracle kya hai? | Ek service jo **bahar ki dunya ka data** (price, weather, sports result) blockchain pe laati hai. |
| Chainlink kya karta hai? | Bohat se **alag alag nodes** price laate hain, un ka **average/median** nikal kar ek contract (price feed / aggregator) mein likh dete hain. Isi ko **decentralized oracle network** kehte hain. |
| Hum price kaise parhte hain? | Price feed contract ka function `latestRoundData()` call karte hain, `AggregatorV3Interface` ke zariye. |

⚠️ **Oracle problem:** agar sirf ek centralized source ho aur woh ghalat price de, to contract bhi ghalat chalega. Isi liye decentralized oracle (bohat se nodes) behtar hai.

---

## 3. Decimals ka hisaab ⭐⭐

Solidity mein **decimal (float) nahi hota**, is liye sab kuch bare integers mein rakhte hain.

| Cheez | Kitne decimals | Misaal |
|---|---|---|
| ETH (wei) | 18 | 1 ETH = `1e18` wei |
| Chainlink ETH/USD answer | **8** | $2000 = `2000_00000000` = `2000e8` |
| Hamara USD hisaab | 18 | $5 = `5e18` (`MINIMUM_USD`) |

**Step by step (1 ETH bheja, price $2000):**
```
answer       = 2000e8                       (Chainlink, 8 decimals)
ethPrice     = 2000e8 * 1e10 = 2000e18      (18 decimals pe le aaye)
ethAmount    = 1e18                         (1 ETH in wei)
usd          = (2000e18 * 1e18) / 1e18 = 2000e18   → $2000
```
- ⭐ **Pehle multiply, phir divide.** Agar pehle divide karte to chhoti value 0 ban jati (decimal kat jata).
- $5 ke liye kitna ETH chahiye? `5 / 2000 = 0.0025 ETH`. Test `test_FundExactlyFiveDollarsWorks` yahi check karta hai.

---

## 4. Interface, Library, `using for`

### Interface
```solidity
interface AggregatorV3Interface {
    function latestRoundData() external view returns (uint80, int256 answer, uint256, uint256, uint80);
    ...
}
```
- Interface = **wada**. Sirf function signatures, body nahi.
- `AggregatorV3Interface(0x694A...)` likhne se hum compiler ko batate hain: "is address pe yeh functions maujood hain". Phir `.latestRoundData()` call kar sakte hain.
- Humne interface **khud** `src/interfaces` mein likha, taake Chainlink ki poori library install na karni pare.

### Library
| | Contract | Library |
|---|---|---|
| Apni storage | ✅ | ❌ |
| ETH rakh sakta hai | ✅ | ❌ |
| Kaam | Asal logic aur data | Reusable helper functions |

```solidity
using PriceConverter for uint256;
msg.value.getConversionRate(s_priceFeed);   // = PriceConverter.getConversionRate(msg.value, s_priceFeed)
```
`using A for B` ka matlab: B type ki har value pe A ke functions aise call karo jaise woh us ke apne hon. **Pehla parameter** khud woh value ban jati hai.

---

## 5. constant vs immutable (gas bachao)

| | Kab set hota hai | Misaal | Naming style |
|---|---|---|---|
| `constant` | Code likhte waqt | `MINIMUM_USD = 5e18` | ALL_CAPS |
| `immutable` | Constructor mein ek dafa | `i_owner = msg.sender` | `i_` prefix |
| Normal storage | Kabhi bhi badal sakta hai | `s_funders` | `s_` prefix |

Dono (constant / immutable) **storage mein nahi**, bytecode mein hote hain, is liye parhna bohat sasta hai.

---

## 6. fund() aur withdraw() ka flow

```
Ali  ──fund{0.1 ETH}──►  FundMe  ──latestRoundData()──►  Chainlink feed
                          │  ($200 ≥ $5 ✅)
                          ├─ s_funders.push(Ali)           (pehli dafa ho to)
                          └─ s_addressToAmountFunded[Ali] += 0.1 ETH

Owner ──withdraw()──►  FundMe:  1. har funder ka amount = 0
                                2. s_funders = new address[](0)
                                3. call{value: balance} → Owner
```

### Checks-Effects-Interactions (CEI) ⭐
1. **Checks:** `onlyOwner`
2. **Effects:** state badlo (mappings zero, array khaali)
3. **Interactions:** sab se aakhir mein bahar ETH bhejo

Wajah: agar pehle ETH bhejte aur receiver ka contract wapas hamare function ko call kar deta (**reentrancy**), to purana state abhi tak saaf nahi hota.

### ETH bhejne ke 3 tareeqe
| Tareeqa | Gas | Fail hone pe | Recommended? |
|---|---|---|---|
| `transfer` | 2300 fix | Khud revert | ❌ (purana) |
| `send` | 2300 fix | `false` return | ❌ |
| `call{value: x}("")` | Saari bachi gas | `(bool, bytes)` return, khud check karo | ✅ |

---

## 7. receive aur fallback

| Kya bheja | Kaun chalega |
|---|---|
| Sirf ETH, data khaali | `receive()` |
| ETH + kisi aise function ka data jo maujood nahi | `fallback()` |
| Koi function jo maujood hai | Wohi function |

Hum dono mein `fund()` call karte hain. Faida: koi MetaMask se seedha contract address pe ETH bhej de, to bhi us ka naam `s_funders` mein aa jaye aur $5 wali shart bhi lage.

---

## 8. Mock aur HelperConfig ⭐

- Local chain (Anvil / `forge test`) pe **Chainlink ka koi contract nahi** hai. `0x694A...` pe wahan kuch bhi nahi.
- Is liye **mock** banaya: `MockV3Aggregator`, jo wahi functions deta hai magar price hum khud set karte hain (`2000e8`). Test mein `updateAnswer(1000e8)` se price gira bhi sakte hain.
- `HelperConfig` network dekhta hai:

| `block.chainid` | Network | Price feed |
|---|---|---|
| `11155111` | Sepolia | Asli Chainlink `0x694AA1769357215DE4FAC081bf1f309aDC325306` |
| Koi aur (`31337`) | Anvil / test | Mock deploy karo |

Faida: **ek hi deploy script** har network pe chalta hai, code mein address hardcode nahi karna parta.

---

## 9. Tests ka khulasa

| Test | Kya prove karta hai |
|---|---|
| `test_RevertWhen_FundBelowFiveDollars` | $2 bhejo to `FundMe__NotEnoughEth(2e18, 5e18)` |
| `test_FundExactlyFiveDollarsWorks` | Bilkul $5 (0.0025 ETH) chal jata hai (`<` use kiya, `<=` nahi) |
| `test_FundTwiceDoesNotDuplicateFunder` | Do dafa fund pe array mein ek hi entry, amount jama |
| `test_MinimumDependsOnPrice` | Price $1000 hui to wohi 0.0025 ETH ab kam hai |
| `test_ReceiveCallsFund` / `test_FallbackCallsFund` | Seedha ETH bhi record hota hai |
| `test_RevertWhen_NonOwnerWithdraws` | `FundMe__NotOwner` |
| `test_OwnerWithdrawsMultipleFunders` | 10 funders, sab ka record zero, owner ko poora balance |
| `test_RevertWhen_OwnerCannotReceiveEth` | Owner ETH na le sake to `FundMe__WithdrawFailed` |
| `test_HelperConfigSepoliaFeed` | `vm.chainId(11155111)` pe asli feed address |
| `testFuzz_FundAmounts` | 256 random amounts: $5 se kam → revert, warna record |
| `testFuzz_WithdrawResetsEverything` | 1 se 30 funders, withdraw ke baad sab saaf |

Naye cheatcodes: `hoax(addr, amount)` = `vm.deal` + `vm.prank` ek saath. `vm.chainId(id)` = chain id badlo. `bound(x, min, max)` = fuzz value ko range mein rakho.

⚠️ Test mein ek ghalti hui thi: `vm.prank(bob)` ke baad `fundMe.MINIMUM_USD()` call kiya to **prank us call pe lag gaya**, `fund()` pe nahi. Sabaq: `vm.prank` sirf **agli ek** external call pe lagta hai, is liye view calls prank se **pehle** karo.

---

## 10. Code walkthrough

### Part 1: PriceConverter.getPrice()
```solidity
function getPrice(AggregatorV3Interface priceFeed) internal view returns (uint256) {
    (, int256 answer,,,) = priceFeed.latestRoundData();
    return uint256(answer) * 1e10;
}
```
- `latestRoundData()` 5 values deta hai. Hamein sirf dusri (`answer`) chahiye, baqi ki jagah khaali comma.
- `answer` **`int256`** hai (Chainlink negative bhi support karta hai, magar ETH price negative nahi hoti), is liye `uint256(...)` cast.
- `* 1e10`: 8 decimals → 18 decimals.
- `internal`: library ka function contract ke andar hi "chipak" jata hai, alag call nahi hoti.

### Part 2: PriceConverter.getConversionRate()
```solidity
function getConversionRate(uint256 ethAmount, AggregatorV3Interface priceFeed) internal view returns (uint256) {
    uint256 ethPrice = getPrice(priceFeed);
    uint256 ethAmountInUsd = (ethPrice * ethAmount) / 1e18;
    return ethAmountInUsd;
}
```
- Dono numbers 18 decimals mein. Multiply se 36 decimals ho jate, is liye `/ 1e18`.

### Part 3: State variables
```solidity
using PriceConverter for uint256;
uint256 public constant MINIMUM_USD = 5e18;
address public immutable i_owner;
AggregatorV3Interface private immutable s_priceFeed;
address[] private s_funders;
mapping(address => uint256) private s_addressToAmountFunded;
```
- `s_funders` array isliye kyunke **mapping pe loop nahi chalta**, aur withdraw mein har funder ka record zero karna hai.
- Variables `private` hain aur bahar ke liye getters (`getFunder`, ...) banaye. Yeh saaf API deta hai.

### Part 4: Constructor aur modifier
```solidity
modifier onlyOwner() {
    if (msg.sender != i_owner) revert FundMe__NotOwner();
    _;
}
constructor(address priceFeed) {
    i_owner = msg.sender;
    s_priceFeed = AggregatorV3Interface(priceFeed);
}
```
- Price feed ka address **bahar se** (constructor parameter) aata hai, hardcode nahi. Isi wajah se Sepolia aur local dono pe chalta hai.

### Part 5: fund() ⭐
```solidity
function fund() public payable {
    uint256 sentUsd = msg.value.getConversionRate(s_priceFeed);
    if (sentUsd < MINIMUM_USD) revert FundMe__NotEnoughEth(sentUsd, MINIMUM_USD);
    if (s_addressToAmountFunded[msg.sender] == 0) {
        s_funders.push(msg.sender);
    }
    s_addressToAmountFunded[msg.sender] += msg.value;
    emit Funded(msg.sender, msg.value);
}
```
- `payable`: is ke baghair ETH bhejne pe revert hota.
- `public` (external nahi), kyunke `receive()` aur `fallback()` isay **andar se** call karte hain.
- Revert hone pe ETH khud wapas chala jata hai (poori transaction undo).
- `== 0` check: pehli dafa aane wala hi array mein jaye, duplicate na bane.

### Part 6: withdraw() ⭐
```solidity
function withdraw() external onlyOwner {
    uint256 fundersLength = s_funders.length;
    for (uint256 i = 0; i < fundersLength; i++) {
        address funder = s_funders[i];
        s_addressToAmountFunded[funder] = 0;
    }
    s_funders = new address[](0);

    uint256 amount = address(this).balance;
    emit Withdrawn(i_owner, amount);
    (bool success,) = payable(i_owner).call{value: amount}("");
    if (!success) revert FundMe__WithdrawFailed();
}
```
- `fundersLength` ek dafa storage se parha, har loop pe nahi (gas bachat).
- `new address[](0)`: array ko nayi khaali array se badal diya.
- CEI: pehle state saaf, phir `call`.
- `call` fail ho to `success = false`. Hum check kar ke revert karte hain, warna ETH contract mein reh jata magar records saaf ho jate.

### Part 7: receive / fallback
```solidity
receive() external payable { fund(); }
fallback() external payable { fund(); }
```

### Part 8: HelperConfig + DeployFundMe
```solidity
constructor() {
    if (block.chainid == SEPOLIA_CHAIN_ID) activeNetworkConfig = getSepoliaEthConfig();
    else activeNetworkConfig = getOrCreateAnvilEthConfig();
}
// DeployFundMe.run():
HelperConfig helperConfig = new HelperConfig();          // broadcast se PEHLE
address ethUsdPriceFeed = helperConfig.activeNetworkConfig();
vm.startBroadcast();
FundMe fundMe = new FundMe(ethUsdPriceFeed);
vm.stopBroadcast();
```
- `HelperConfig` broadcast se pehle banaya taake woh khud ek asli transaction na bane (mock ka deploy apna alag `startBroadcast` rakhta hai).
- `activeNetworkConfig()` public struct ka getter hai. Struct mein ek hi field hai, is liye seedha `address` milta hai.

---

## 11. Aam ghaltiyan

| Ghalti | Sahi |
|---|---|
| `msg.value >= 5` likhna | `msg.value` **wei** mein hai, USD mein nahi. Pehle convert karo |
| Chainlink ke 8 decimals bhool jana | `* 1e10` kar ke 18 pe lao |
| Pehle divide phir multiply | Pehle multiply, phir divide |
| Withdraw mein pehle ETH bhejna, phir state saaf karna | CEI: pehle state, phir `call` |
| `call` ka `success` check na karna | `if (!success) revert ...` |
| Price feed address hardcode karna | Constructor parameter + HelperConfig |
| Local test mein asli Chainlink address use karna | Local pe woh contract maujood hi nahi. Mock use karo |
| `receive` na rakhna | Seedha ETH bhejne wale ka record nahi banega (ya revert) |

---

## 12. Ek line mein yaad karo
- **Oracle** = bahar ka data blockchain pe. **Chainlink** = decentralized oracle network
- Contract khud API call nahi kar sakta, kyunke har node ka result **same** hona chahiye (deterministic)
- **ETH = 18 decimals**, **Chainlink ETH/USD = 8 decimals** → `* 1e10`
- **Pehle multiply, phir divide**
- **Interface** = wada (sirf signatures). **Library** = reusable functions, na storage na ETH
- `using PriceConverter for uint256` → `msg.value.getConversionRate(feed)`
- **constant** = code mein fix, **immutable** = constructor mein fix, dono sastay
- **withdraw** = onlyOwner + CEI + `call` + success check
- **receive** = khaali data ke saath ETH, **fallback** = anjaan function
- **Mock** = local ke liye nakli price feed. **HelperConfig** = chainid dekh kar sahi feed
