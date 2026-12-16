// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AggregatorV3Interface} from "../../src/interfaces/AggregatorV3Interface.sol";

/// @title MockV3Aggregator
/// @notice Nakli (mock) Chainlink price feed. Local chain (Anvil / forge test) pe asli Chainlink nahi hota,
/// is liye yeh contract wahi functions deta hai aur price hum khud set karte hain.
contract MockV3Aggregator is AggregatorV3Interface {
    uint256 public constant override version = 4;

    uint8 public override decimals; // asli ETH/USD feed ki tarah 8
    int256 public latestAnswer; // abhi ki price
    uint256 public latestTimestamp;
    uint256 public latestRound;

    constructor(uint8 _decimals, int256 _initialAnswer) {
        decimals = _decimals;
        updateAnswer(_initialAnswer);
    }

    /// @notice Test mein price badalne ke liye (misaal: ETH gir kar $1000 ho gaya)
    function updateAnswer(int256 _answer) public {
        latestAnswer = _answer;
        latestTimestamp = block.timestamp;
        latestRound++;
    }

    function latestRoundData()
        external
        view
        override
        returns (uint80 roundId, int256 answer, uint256 startedAt, uint256 updatedAt, uint80 answeredInRound)
    {
        return (uint80(latestRound), latestAnswer, latestTimestamp, latestTimestamp, uint80(latestRound));
    }

    function description() external pure override returns (string memory) {
        return "v0.8/tests/MockV3Aggregator.sol";
    }
}
