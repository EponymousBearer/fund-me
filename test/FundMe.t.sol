// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {FundMe} from "../src/FundMe.sol";
import {PriceConverter} from "../src/PriceConverter.sol";
import {AggregatorV3Interface} from "../src/interfaces/AggregatorV3Interface.sol";
import {DeployFundMe} from "../script/DeployFundMe.s.sol";
import {HelperConfig} from "../script/HelperConfig.s.sol";
import {MockV3Aggregator} from "./mocks/MockV3Aggregator.sol";

contract FundMeTest is Test {
    FundMe fundMe;
    HelperConfig helperConfig;
    address owner;

    address alice = makeAddr("alice");
    address bob = makeAddr("bob");

    uint256 constant SEND_VALUE = 0.1 ether; // $2000 price pe = $200
    uint256 constant STARTING_BALANCE = 10 ether;

    event Funded(address indexed funder, uint256 amount);

    // Har test se pehle: deploy script chala kar naya FundMe (mock feed ke saath)
    function setUp() public {
        DeployFundMe deployer = new DeployFundMe();
        (fundMe, helperConfig) = deployer.run();
        owner = fundMe.i_owner();
        vm.deal(alice, STARTING_BALANCE);
        vm.deal(bob, STARTING_BALANCE);
    }

    // Helper modifier: alice pehle hi fund kar chuki ho
    modifier funded() {
        vm.prank(alice);
        fundMe.fund{value: SEND_VALUE}();
        _;
    }

    // ---------------- Deploy / config ----------------

    function test_MinimumUsdIsFive() public view {
        assertEq(fundMe.MINIMUM_USD(), 5e18);
    }

    function test_DeployScriptUsesHelperConfigFeed() public view {
        address feed = helperConfig.activeNetworkConfig();
        assertEq(address(fundMe.getPriceFeed()), feed);
        assertTrue(feed != address(0));
    }

    function test_OwnerIsDeployer() public view {
        // Script mein broadcast default sender se hota hai, wahi owner bana
        assertEq(owner, msg.sender);
    }

    function test_PriceFeedVersion() public view {
        assertEq(fundMe.getVersion(), 4);
    }

    function test_HelperConfigSepoliaFeed() public {
        vm.chainId(11155111); // Sepolia ki tarah act karo
        HelperConfig sepoliaConfig = new HelperConfig();
        assertEq(sepoliaConfig.activeNetworkConfig(), 0x694AA1769357215DE4FAC081bf1f309aDC325306);
    }

    // ---------------- PriceConverter ----------------

    function test_ConversionRate() public view {
        // 1 ETH * $2000 = $2000 (18 decimals)
        assertEq(fundMe.getUsdValue(1 ether), 2000e18);
        // 0.0025 ETH * $2000 = $5 (bilkul minimum)
        assertEq(fundMe.getUsdValue(0.0025 ether), 5e18);
    }

    // ---------------- fund() ----------------

    function test_RevertWhen_FundBelowFiveDollars() public {
        // 0.001 ETH = $2 → kam hai
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(FundMe.FundMe__NotEnoughEth.selector, 2e18, 5e18));
        fundMe.fund{value: 0.001 ether}();
    }

    function test_RevertWhen_FundWithZero() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(FundMe.FundMe__NotEnoughEth.selector, 0, 5e18));
        fundMe.fund();
    }

    function test_FundExactlyFiveDollarsWorks() public {
        vm.prank(alice);
        fundMe.fund{value: 0.0025 ether}();
        assertEq(fundMe.getAddressToAmountFunded(alice), 0.0025 ether);
    }

    function test_FundUpdatesDataStructures() public funded {
        assertEq(fundMe.getAddressToAmountFunded(alice), SEND_VALUE);
        assertEq(fundMe.getFunder(0), alice);
        assertEq(fundMe.getFundersCount(), 1);
        assertEq(address(fundMe).balance, SEND_VALUE);
    }

    function test_FundTwiceDoesNotDuplicateFunder() public funded {
        vm.prank(alice);
        fundMe.fund{value: SEND_VALUE}();
        assertEq(fundMe.getFundersCount(), 1); // array mein ek hi dafa
        assertEq(fundMe.getAddressToAmountFunded(alice), 2 * SEND_VALUE); // magar amount jama
    }

    function test_FundEmitsEvent() public {
        vm.expectEmit(true, false, false, true, address(fundMe));
        emit Funded(alice, SEND_VALUE);
        vm.prank(alice);
        fundMe.fund{value: SEND_VALUE}();
    }

    function test_MinimumDependsOnPrice() public {
        // ETH ki price $2000 se gir kar $1000 ho gayi
        MockV3Aggregator(address(fundMe.getPriceFeed())).updateAnswer(1000e8);
        // Ab 0.0025 ETH sirf $2.5 hai → revert
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(FundMe.FundMe__NotEnoughEth.selector, 2.5e18, 5e18));
        fundMe.fund{value: 0.0025 ether}();
    }

    // ---------------- receive / fallback ----------------

    function test_ReceiveCallsFund() public {
        vm.prank(alice);
        (bool ok,) = address(fundMe).call{value: SEND_VALUE}(""); // khaali data → receive()
        assertTrue(ok);
        assertEq(fundMe.getAddressToAmountFunded(alice), SEND_VALUE);
        assertEq(fundMe.getFunder(0), alice);
    }

    function test_FallbackCallsFund() public {
        vm.prank(alice);
        (bool ok,) = address(fundMe).call{value: SEND_VALUE}(abi.encodeWithSignature("doesNotExist()")); // → fallback()
        assertTrue(ok);
        assertEq(fundMe.getAddressToAmountFunded(alice), SEND_VALUE);
    }

    function test_RevertWhen_ReceiveBelowMinimum() public {
        vm.prank(alice);
        (bool ok,) = address(fundMe).call{value: 1 wei}("");
        assertFalse(ok); // receive → fund → revert
    }

    // ---------------- withdraw() ----------------

    function test_RevertWhen_NonOwnerWithdraws() public funded {
        vm.prank(alice);
        vm.expectRevert(FundMe.FundMe__NotOwner.selector);
        fundMe.withdraw();
    }

    function test_OwnerWithdrawsSingleFunder() public funded {
        uint256 ownerStart = owner.balance;
        uint256 contractStart = address(fundMe).balance;

        vm.prank(owner);
        fundMe.withdraw();

        assertEq(address(fundMe).balance, 0);
        assertEq(owner.balance, ownerStart + contractStart);
        assertEq(fundMe.getAddressToAmountFunded(alice), 0);
        assertEq(fundMe.getFundersCount(), 0);
    }

    function test_OwnerWithdrawsMultipleFunders() public {
        // 10 alag funders (address 1 se 10 tak)
        uint160 numberOfFunders = 10;
        for (uint160 i = 1; i <= numberOfFunders; i++) {
            hoax(address(i), SEND_VALUE); // hoax = vm.prank + vm.deal ek saath
            fundMe.fund{value: SEND_VALUE}();
        }
        assertEq(fundMe.getFundersCount(), numberOfFunders);

        uint256 ownerStart = owner.balance;
        uint256 contractStart = address(fundMe).balance;
        assertEq(contractStart, SEND_VALUE * numberOfFunders);

        vm.prank(owner);
        fundMe.withdraw();

        assertEq(address(fundMe).balance, 0);
        assertEq(owner.balance, ownerStart + contractStart);
        assertEq(fundMe.getFundersCount(), 0);
        for (uint160 i = 1; i <= numberOfFunders; i++) {
            assertEq(fundMe.getAddressToAmountFunded(address(i)), 0);
        }
    }

    function test_CanFundAgainAfterWithdraw() public funded {
        vm.prank(owner);
        fundMe.withdraw();
        vm.prank(alice);
        fundMe.fund{value: SEND_VALUE}();
        assertEq(fundMe.getFundersCount(), 1);
        assertEq(fundMe.getAddressToAmountFunded(alice), SEND_VALUE);
    }

    function test_RevertWhen_OwnerCannotReceiveEth() public {
        // Aisa owner jo ETH accept na kare (koi receive/fallback nahi) → withdraw fail
        vm.prank(address(this)); // yeh test contract khud ETH accept nahi karta
        FundMe badFundMe = new FundMe(address(fundMe.getPriceFeed()));
        vm.prank(alice);
        badFundMe.fund{value: SEND_VALUE}();

        vm.expectRevert(FundMe.FundMe__WithdrawFailed.selector);
        badFundMe.withdraw();
    }

    // ---------------- Fuzz ----------------

    /// Foundry random amounts dalta hai: $5 ya upar → kamyab, neeche → revert
    function testFuzz_FundAmounts(uint96 amount) public {
        vm.deal(bob, amount);
        uint256 usd = fundMe.getUsdValue(amount);
        uint256 minimum = fundMe.MINIMUM_USD(); // prank se PEHLE parho, warna prank is call pe lag jata
        vm.prank(bob);
        if (usd < minimum) {
            vm.expectRevert(abi.encodeWithSelector(FundMe.FundMe__NotEnoughEth.selector, usd, 5e18));
            fundMe.fund{value: amount}();
        } else {
            fundMe.fund{value: amount}();
            assertEq(fundMe.getAddressToAmountFunded(bob), amount);
            assertEq(address(fundMe).balance, amount);
        }
    }

    /// Kitne bhi funders hon, withdraw ke baad sab zero
    function testFuzz_WithdrawResetsEverything(uint8 funders) public {
        funders = uint8(bound(funders, 1, 30));
        for (uint160 i = 1; i <= funders; i++) {
            hoax(address(i + 100), SEND_VALUE);
            fundMe.fund{value: SEND_VALUE}();
        }
        uint256 ownerStart = owner.balance;
        vm.prank(owner);
        fundMe.withdraw();
        assertEq(owner.balance, ownerStart + SEND_VALUE * funders);
        assertEq(fundMe.getFundersCount(), 0);
    }
}
