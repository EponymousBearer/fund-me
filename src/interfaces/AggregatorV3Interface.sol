// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title AggregatorV3Interface
/// @notice Chainlink price feed ka interface (sirf woh functions jo hamein chahiye).
/// Interface = "wada": is mein sirf function signatures hain, body nahi.
/// Asal code Chainlink ke deployed contract mein hai, hum sirf us se baat karte hain.
interface AggregatorV3Interface {
    // Price kitne decimals mein aati hai (ETH/USD ke liye 8)
    function decimals() external view returns (uint8);

    // Feed ka naam, misaal: "ETH / USD"
    function description() external view returns (string memory);

    // Feed ka version number
    function version() external view returns (uint256);

    // Sab se taaza price. "answer" asal price hai (8 decimals ke saath)
    function latestRoundData()
        external
        view
        returns (uint80 roundId, int256 answer, uint256 startedAt, uint256 updatedAt, uint80 answeredInRound);
}
