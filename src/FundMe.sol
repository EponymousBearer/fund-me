// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AggregatorV3Interface} from "./interfaces/AggregatorV3Interface.sol";
import {PriceConverter} from "./PriceConverter.sol";

/// @title FundMe
/// @notice Saada crowdfunding contract: log ETH bhejte hain (kam az kam $5 ke barabar),
/// aur sirf owner saara paisa nikal sakta hai. ETH ki USD price Chainlink oracle se aati hai.
contract FundMe {
    // Library ko uint256 ke saath jor diya: ab msg.value.getConversionRate(...) likh sakte hain
    using PriceConverter for uint256;

    // ---------- Custom errors (require string se saste) ----------
    error FundMe__NotOwner();
    error FundMe__NotEnoughEth(uint256 sentUsd, uint256 minimumUsd);
    error FundMe__WithdrawFailed();

    // ---------- Events (frontend ke liye log) ----------
    event Funded(address indexed funder, uint256 amount);
    event Withdrawn(address indexed owner, uint256 amount);

    // ---------- Constants aur immutables ----------
    // $5, 18 decimals mein. constant = code mein hi fix, storage mein nahi (gas bachti hai)
    uint256 public constant MINIMUM_USD = 5e18;
    // Owner deploy ke waqt ek dafa set hota hai. immutable = constructor mein fix, phir kabhi nahi badlega
    address public immutable i_owner;
    // Chainlink price feed ka address (Sepolia pe asli, local pe mock)
    AggregatorV3Interface private immutable s_priceFeed;

    // ---------- State (storage) ----------
    // Kis kis ne fund kiya (mapping pe loop nahi chal sakta, is liye array bhi rakha)
    address[] private s_funders;
    // Har funder ne kul kitna wei bheja
    mapping(address => uint256) private s_addressToAmountFunded;

    // ---------- Modifier ----------
    modifier onlyOwner() {
        if (msg.sender != i_owner) revert FundMe__NotOwner();
        _; // yahan asal function chalega
    }

    /// @param priceFeed Chainlink ETH/USD feed ka address (HelperConfig deta hai)
    constructor(address priceFeed) {
        i_owner = msg.sender; // deploy karne wala owner
        s_priceFeed = AggregatorV3Interface(priceFeed); // address ko interface mein lapeta
    }

    /// @notice ETH bhejo. Kam az kam $5 ke barabar hona chahiye.
    function fund() public payable {
        uint256 sentUsd = msg.value.getConversionRate(s_priceFeed); // wei → USD (18 decimals)
        if (sentUsd < MINIMUM_USD) revert FundMe__NotEnoughEth(sentUsd, MINIMUM_USD);

        // Pehli dafa aaya hai to list mein daalo (taake array mein duplicate na hon)
        if (s_addressToAmountFunded[msg.sender] == 0) {
            s_funders.push(msg.sender);
        }
        s_addressToAmountFunded[msg.sender] += msg.value;
        emit Funded(msg.sender, msg.value);
    }

    /// @notice Owner saara ETH nikalta hai. Pehle record saaf, phir paisa bhejo (CEI pattern).
    function withdraw() external onlyOwner {
        // 1. Effects: har funder ka record zero karo
        uint256 fundersLength = s_funders.length; // storage se ek hi dafa parha (gas bachao)
        for (uint256 i = 0; i < fundersLength; i++) {
            address funder = s_funders[i];
            s_addressToAmountFunded[funder] = 0;
        }
        // Array ko bilkul nayi khaali array bana do
        s_funders = new address[](0);

        // 2. Interaction: ETH bhejo. call recommended tareeqa hai (transfer/send ki 2300 gas limit nahi)
        uint256 amount = address(this).balance;
        emit Withdrawn(i_owner, amount);
        (bool success,) = payable(i_owner).call{value: amount}("");
        if (!success) revert FundMe__WithdrawFailed();
    }

    // Koi seedha ETH bheje (bina data ke) to bhi fund() chale aur record bane
    receive() external payable {
        fund();
    }

    // Koi ghalat function call kare (ya data ke saath ETH bheje) to bhi fund() chale
    fallback() external payable {
        fund();
    }

    // ---------- View / getter functions ----------
    function getAddressToAmountFunded(address funder) external view returns (uint256) {
        return s_addressToAmountFunded[funder];
    }

    function getFunder(uint256 index) external view returns (address) {
        return s_funders[index];
    }

    function getFundersCount() external view returns (uint256) {
        return s_funders.length;
    }

    function getPriceFeed() external view returns (AggregatorV3Interface) {
        return s_priceFeed;
    }

    /// @notice Price feed ka version (feed sahi jura hai ya nahi, check karne ke liye)
    function getVersion() external view returns (uint256) {
        return s_priceFeed.version();
    }

    /// @notice Kisi bhi wei amount ki USD value (18 decimals) — frontend ke liye helper
    function getUsdValue(uint256 ethAmount) external view returns (uint256) {
        return ethAmount.getConversionRate(s_priceFeed);
    }
}
