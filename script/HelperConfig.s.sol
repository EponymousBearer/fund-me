// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {MockV3Aggregator} from "../test/mocks/MockV3Aggregator.sol";

/// @title HelperConfig
/// @notice Network dekh kar sahi price feed address deta hai.
/// Sepolia (chainid 11155111) → Chainlink ka asli ETH/USD feed.
/// Koi aur chain (Anvil 31337 / forge test) → mock feed deploy karta hai.
contract HelperConfig is Script {
    struct NetworkConfig {
        address priceFeed; // ETH/USD price feed ka address
    }

    uint256 public constant SEPOLIA_CHAIN_ID = 11155111;
    uint8 public constant DECIMALS = 8; // Chainlink ETH/USD 8 decimals deta hai
    int256 public constant INITIAL_PRICE = 2000e8; // mock mein 1 ETH = $2000

    NetworkConfig public activeNetworkConfig;

    constructor() {
        if (block.chainid == SEPOLIA_CHAIN_ID) {
            activeNetworkConfig = getSepoliaEthConfig();
        } else {
            activeNetworkConfig = getOrCreateAnvilEthConfig();
        }
    }

    function getSepoliaEthConfig() public pure returns (NetworkConfig memory) {
        // Chainlink docs se: Sepolia ETH/USD feed
        return NetworkConfig({priceFeed: 0x694AA1769357215DE4FAC081bf1f309aDC325306});
    }

    function getOrCreateAnvilEthConfig() public returns (NetworkConfig memory) {
        // Pehle se mock ban chuka hai to dobara mat banao
        if (activeNetworkConfig.priceFeed != address(0)) {
            return activeNetworkConfig;
        }
        vm.startBroadcast();
        MockV3Aggregator mockPriceFeed = new MockV3Aggregator(DECIMALS, INITIAL_PRICE);
        vm.stopBroadcast();
        return NetworkConfig({priceFeed: address(mockPriceFeed)});
    }
}
