# Assignment 4: Fund Me

**Course:** Saylani Mass IT Training. Blockchain & Smart Contract Development
**Topic:** Crowdfunding contract with a Chainlink price feed (oracle)
**Tooling:** Solidity 0.8.24 · Foundry

`FundMe` is a simple crowdfunding contract. Anyone can send ETH to it, but only if the amount is worth
**at least $5 USD**. A smart contract cannot fetch the ETH price from the internet by itself, so the
contract reads it from a **Chainlink ETH/USD price feed** (an *oracle*). Only the owner (the deployer)
can withdraw the collected ETH. Plain ETH transfers to the contract are also counted as funding via
`receive()` / `fallback()`.

For local testing there is no real Chainlink feed, so `HelperConfig` deploys a **mock price feed**
(`MockV3Aggregator`, 1 ETH = $2000). On Sepolia it uses the real feed
`0x694AA1769357215DE4FAC081bf1f309aDC325306`.

- 📘 Full theory notes and a line-by-line code walkthrough (Roman Urdu): [NOTES.md](NOTES.md)


<!-- sepolia-deployment:start -->

## Sepolia Testnet Deployment (verified on Etherscan)

Deployed with Foundry (`forge script ... --broadcast --verify`) by `0xE4A1B4F4b145eaaE81AAf90211e35A60c1A1d7D4`. Chain ID 11155111.

| Script | Contract | Address (verified source) | Tx |
|---|---|---|---|
| `DeployFundMe.s.sol` | FundMe | [`0x84da0b6c340b51dbbb59cf54bba325e1e6d6c2e5`](https://sepolia.etherscan.io/address/0x84da0b6c340b51dbbb59cf54bba325e1e6d6c2e5#code) | [`0x581a6d0a…`](https://sepolia.etherscan.io/tx/0x581a6d0a074bfc79d15636ef66ad97b4cfe0388b0a43ff2bffc23f2c507f888f) |

On Sepolia the contract uses the real Chainlink ETH/USD feed `0x694AA1769357215DE4FAC081bf1f309aDC325306` (selected by `HelperConfig`).

<!-- sepolia-deployment:end -->

---

## 1. Project structure

```
04-fund-me/
├── src/
│   ├── FundMe.sol                          Main contract (fund, withdraw, receive, fallback)
│   ├── PriceConverter.sol                  Library: ETH amount → USD value using the price feed
│   └── interfaces/AggregatorV3Interface.sol  Minimal Chainlink price feed interface (no external dependency)
├── script/
│   ├── HelperConfig.s.sol                  Picks the Sepolia feed, or deploys a mock on local chains
│   └── DeployFundMe.s.sol                  Deploys FundMe with the right feed
├── test/
│   ├── FundMe.t.sol                        23 tests (unit, revert paths, 2 fuzz tests, deploy script)
│   └── mocks/MockV3Aggregator.sol          Fake Chainlink feed for local tests
└── NOTES.md                                Theory and walkthrough
```

## 2. How to run

```bash
git clone --recursive <this-repo>
cd 04-fund-me
forge build
forge test -vv

# local deployment (mock price feed is deployed automatically)
anvil
forge script script/DeployFundMe.s.sol --rpc-url http://127.0.0.1:8545 --broadcast --private-key <anvil-private-key>

# Sepolia deployment (uses the real Chainlink ETH/USD feed)
forge script script/DeployFundMe.s.sol --rpc-url $SEPOLIA_RPC_URL --broadcast --account <keystore-account>
```

## 3. Contract functions

| Function | Who | Description |
|---|---|---|
| `fund()` *payable* | anyone | Send ETH worth ≥ $5 (checked via Chainlink). Records the funder and amount |
| `withdraw()` | owner only | Resets every funder's amount, clears the funders array, sends the whole balance to the owner with `call` |
| `receive()` | anyone | Plain ETH transfer (no data) → calls `fund()` |
| `fallback()` | anyone | Unknown function / ETH with data → calls `fund()` |
| `getAddressToAmountFunded(addr)` | view | Total wei funded by an address |
| `getFunder(index)`, `getFundersCount()` | view | Read the funders array |
| `getPriceFeed()`, `getVersion()` | view | Price feed address and its version |
| `getUsdValue(ethAmount)` | view | USD value (18 decimals) of a wei amount |
| `MINIMUM_USD` | constant | `5e18` = $5 with 18 decimals |
| `i_owner` | immutable | Deployer address |

**Library `PriceConverter`:** `getPrice(feed)` returns the ETH price with 18 decimals;
`getConversionRate(ethAmount, feed)` returns the USD value of a wei amount.

## 4. Concepts → where in code

| Concept | In the code |
|---|---|
| **Oracle** (off-chain data on-chain) | `AggregatorV3Interface.latestRoundData()` in `PriceConverter.getPrice` |
| **Interface** | `src/interfaces/AggregatorV3Interface.sol`; `AggregatorV3Interface(priceFeed)` cast in the constructor |
| **Library + `using for`** | `library PriceConverter`, `using PriceConverter for uint256;` → `msg.value.getConversionRate(...)` |
| **Decimals math** | Feed returns 8 decimals → `* 1e10` to reach 18; `(ethPrice * ethAmount) / 1e18` |
| **constant / immutable** | `MINIMUM_USD` / `i_owner`, `s_priceFeed` |
| **Custom errors** | `FundMe__NotOwner`, `FundMe__NotEnoughEth(sentUsd, minimumUsd)`, `FundMe__WithdrawFailed` |
| **Modifier** | `onlyOwner` |
| **payable / msg.value** | `fund()` |
| **mapping + array** (array because mappings cannot be looped) | `s_addressToAmountFunded`, `s_funders` |
| **Checks-Effects-Interactions** | `withdraw()`: reset state first, send ETH last |
| **Sending ETH with `call`** | `payable(i_owner).call{value: amount}("")` + success check |
| **receive / fallback** | Both route to `fund()` |
| **Mocks in tests** | `test/mocks/MockV3Aggregator.sol` |
| **Multi-network config** | `HelperConfig` uses `block.chainid` (11155111 → Sepolia feed, else mock) |
| **Deploy script tested** | `setUp()` deploys through `DeployFundMe.run()` |
| **Fuzz testing** | `testFuzz_FundAmounts`, `testFuzz_WithdrawResetsEverything` |

## 5. Test results

```
$ forge test
Ran 23 tests for test/FundMe.t.sol:FundMeTest
[PASS] testFuzz_FundAmounts(uint96) (runs: 256, μ: 106165, ~: 81245)
[PASS] testFuzz_WithdrawResetsEverything(uint8) (runs: 256, μ: 959261, ~: 671055)
[PASS] test_CanFundAgainAfterWithdraw() (gas: 281815)
[PASS] test_ConversionRate() (gas: 36209)
[PASS] test_DeployScriptUsesHelperConfigFeed() (gas: 13918)
[PASS] test_FallbackCallsFund() (gas: 123121)
[PASS] test_FundEmitsEvent() (gas: 121659)
[PASS] test_FundExactlyFiveDollarsWorks() (gas: 122707)
[PASS] test_FundTwiceDoesNotDuplicateFunder() (gas: 180725)
[PASS] test_FundUpdatesDataStructures() (gas: 147968)
[PASS] test_HelperConfigSepoliaFeed() (gas: 873438)
[PASS] test_MinimumDependsOnPrice() (gas: 95196)
[PASS] test_MinimumUsdIsFive() (gas: 5903)
[PASS] test_OwnerIsDeployer() (gas: 2458)
[PASS] test_OwnerWithdrawsMultipleFunders() (gas: 1173480)
[PASS] test_OwnerWithdrawsSingleFunder() (gas: 171669)
[PASS] test_PriceFeedVersion() (gas: 9249)
[PASS] test_ReceiveCallsFund() (gas: 135375)
[PASS] test_RevertWhen_FundBelowFiveDollars() (gas: 52183)
[PASS] test_RevertWhen_FundWithZero() (gas: 45496)
[PASS] test_RevertWhen_NonOwnerWithdraws() (gas: 141829)
[PASS] test_RevertWhen_OwnerCannotReceiveEth() (gas: 1077165)
[PASS] test_RevertWhen_ReceiveBelowMinimum() (gas: 50561)
Suite result: ok. 23 passed; 0 failed; 0 skipped; finished in 56.18ms (76.14ms CPU time)

Ran 1 test suite in 57.93ms (56.18ms CPU time): 23 tests passed, 0 failed, 0 skipped (23 total tests)
```
