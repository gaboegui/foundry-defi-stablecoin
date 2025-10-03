// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { ReentrancyGuard } from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import { DescentralizedStableCoin } from "./DescentralizedStableCoin.sol";
import { AggregatorV3Interface } from "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";
import { OracleLib } from "./libraries/OracleLib.sol";

/**
 * @title DSCEngine 
 * @author Gabriel Eguiguren P.
 * @notice this system Engine is designed to be is minimal as possible. 
 *  It is similar to DAI: no governance, no fees, only collateral.
 * 
 * Relative Stability: Anchored or Pegged →> $1.00
 * Stability Mechanism (Minting): Algorithmic (Decentralized)
 * Collateral: Exogenous - Crypto  (wETH & wBTC)
 * 
 * Our DSC system should always be "overcollateralized". At no point, should the value of
 * all collateral < the $ backed value of all the DSC.
 * 
 * @dev This contract is the core of the Decentralized Stablecoin system. It handles all the logic
 * for minting and redeeming DSC, as well as depositing and withdrawing collateral.
 * @dev This contract is based on the MakerDAO DSS system
 * 
 */
contract DSCEngine is ReentrancyGuard {


    // Errors //
    error DSCEngine__MustBeGreaterThanZeroAmount();
    error DSCEngine__TokenAddressesAndPriceFeedAddressesAmountsDontMatch();
    error DSCEngine__TokenNotAllowed(address token);
    error DSCEngine__TransferFailed();
    error DSCEngine__UserBrokeHealthFactor(address user, uint256 healthFactor);
    error DSCEngine__MintFailed();
    error DSCEngine__UserHealthFactorOk();
    error DSCEngine__UserHealthFactorNotImproved();


    // Libraries //
    using OracleLib for AggregatorV3Interface;


    // State Variables //
    uint256 private constant MIN_HEALTH_FACTOR = 100;
    uint256 private constant LIQUIDATION_THRESHOLD = 50; // This means you need to be 200% over-collateralized
    uint256 private constant LIQUIDATION_PRESCISION = 100;
    uint256 private constant LIQUIDATION_REWARD_BONUS = 10; // precentage of reward
    uint256 private constant PRECISION = 1e18;
    uint256 private constant ADDITIONAL_FEED_PRECISION = 1e10;
    uint256 private constant FEED_PRECISION = 1e8; //chainlink docs

    /**
     * @dev Address of the DecentralizedStableCoin contract.
     */
    DescentralizedStableCoin private immutable i_ourStableCoin;
    
    /**
     * @dev Array of collateral token addresses.
     */
    address[] private s_collateralTokens;
    
    /**
     * @dev Mapping of collateral token address to price feed address.
     */
    mapping(address collateralToken => address priceFeed) private s_priceFeeds;
    
    /**
     * @dev Amount of collateral deposited by user.
     */
    mapping(address user => mapping(address collateralToken => uint256 amount)) private s_collateralDeposited;
    
    /**
     * @dev Amount of DSC minted by user.
     */
    mapping (address user => uint amount) s_trackDSCMinted;


    // Events //
    /**
     * @notice Emitted when collateral is deposited.
     * @param user The user who deposited the collateral.
     * @param token The token that was deposited.
     * @param amount The amount of the token that was deposited.
     */
    event CollateralDeposited(address indexed user, address indexed token, uint256 indexed amount);
    
    /**
     * @notice Emitted when collateral is redeemed.
     * @param redeemedFrom The user who the collateral was redeemed from.
     * @param redeemedTo The user who the collateral was redeemed to.
     * @param token The token that was redeemed.
     * @param amount The amount of the token that was redeemed.
     */
    event CollateralRedeemed(address indexed redeemedFrom, address indexed redeemedTo, address indexed token, uint256 amount);


    // Constructor //
    /**
     * @notice Initializes the DSCEngine contract.
     * @param colateralTokenAddresses The addresses of the collateral tokens.
     * @param priceFeedAddresses The addresses of the price feed contracts.
     * @param dscTokenAddress The address of the DecentralizedStableCoin contract.
     */
    constructor(
        address[] memory colateralTokenAddresses, 
        address[] memory priceFeedAddresses, 
        address dscTokenAddress) {
        if (colateralTokenAddresses.length != priceFeedAddresses.length) {
            revert DSCEngine__TokenAddressesAndPriceFeedAddressesAmountsDontMatch();
        }
        // These feeds will be the USD pairs for example ETH/USD or BTC/USD
        // seting wich tokens will allowed as collateral
        for (uint256 i = 0; i < colateralTokenAddresses.length; i++) {
            s_priceFeeds[colateralTokenAddresses[i]] = priceFeedAddresses[i];
            s_collateralTokens.push(colateralTokenAddresses[i]);
        }
        i_ourStableCoin = DescentralizedStableCoin(dscTokenAddress);
    }


    // Modifiers //
    /**
     * @notice Checks if the amount is greater than zero.
     * @param amount The amount to check.
     */
    modifier moreThanZero (uint256 amount) {
        if (amount == 0) {
            revert DSCEngine__MustBeGreaterThanZeroAmount();
        }
        _;
    }

    /**
     * @notice Checks if the token is allowed as collateral.
     * @param token The address of the token to check.
     */   
    modifier isAllowedToken(address token) {
        if (s_priceFeeds[token] == address(0)) {
            revert DSCEngine__TokenNotAllowed(token);
        }
        _;
    }


    // External Functions //
    /**
     * @notice Deposits a collateral token into the system by the user msg.sender.
     * @dev follows CEI patter: Checks (in modifiers) Effects / Interact.
     * @param tokenCollateralContract The address of the collateral token.
     * @param amountCollateral The amount of collateral to deposit.
     */
    function depositCollateral(address tokenCollateralContract, 
        uint256 amountCollateral) public 
            nonReentrant       // ReentrancyGuard modifier prevents reentrancy attacks
            moreThanZero(amountCollateral) 
            isAllowedToken(tokenCollateralContract) {
        // Effects: always first change the STATE VARIABLES of the contract
        // adds the user to storage with collateral and the ammount
        s_collateralDeposited[msg.sender][tokenCollateralContract] += amountCollateral;
        emit CollateralDeposited(msg.sender, tokenCollateralContract, amountCollateral);
        // Interact: with external contracts
        bool success = IERC20(tokenCollateralContract).transferFrom(msg.sender, address(this), amountCollateral);
        if (!success) {
            revert DSCEngine__TransferFailed();
        }
    }
    
    /**
     * @notice Mints our DSC token if the collateral is enough.
     * @param amountDSCToMint The amount of DSC to mint.
     */
    function mintOurDSC(uint256 amountDSCToMint) public moreThanZero(amountDSCToMint) {
        s_trackDSCMinted[msg.sender] += amountDSCToMint;
        // Check if the DSC amount > Collateral value
        _revertIfHealthFactorIsBroken(msg.sender);

        bool success = i_ourStableCoin.mint(msg.sender, amountDSCToMint);
        if (!success) {
            revert DSCEngine__MintFailed();
        }   
    }

    /**
     * @notice This function deposits collateral and mint our Decentralized Stable Coin in one Transaction.
     * @param tokenCollateralContract The address of the collateral token.
     * @param amountCollateral The amount of collateral to deposit.
     * @param amountDSCToMint The amount of DSC to mint.
     */
    function depositCollateralAndMintDSC(address tokenCollateralContract, 
        uint256 amountCollateral, uint256 amountDSCToMint) public {
            depositCollateral(tokenCollateralContract, amountCollateral);
            mintOurDSC(amountDSCToMint);    
    }

    /**
     * @notice Retrieves the collateral checking health factor.
     * @param tokenCollateralContract The address of the collateral token.
     * @param amountCollateral The amount of collateral to redeem.
     */
    function redeemCollateral(address tokenCollateralContract,
        uint256 amountCollateral) public moreThanZero(amountCollateral) nonReentrant {
            
            _redeemCollateral( tokenCollateralContract,  amountCollateral, msg.sender, msg.sender);
            _revertIfHealthFactorIsBroken(msg.sender);
    }

    /**
     * @notice Burns an specific amount of our DSC token.
     * @param amountDSCToBurn The amount of DSC to burn.
     */
    function burnOurDSC(uint256 amountDSCToBurn) public moreThanZero(amountDSCToBurn) {
        _burnDsc(amountDSCToBurn, msg.sender, msg.sender);
        _revertIfHealthFactorIsBroken(msg.sender); // health factor should improve after burning
    }

    /**
     * @notice This function burns DSC and redeems underlying collateral to user in one transaction.
     * @param tokenCollateralContract The address of the collateral token.
     * @param amountCollateral The amount of collateral to redeem.
     * @param amountDSCToBurn The amount of DSC to burn.
     */
    function redeemCollateralAndBurnDSC(address tokenCollateralContract,
        uint256 amountCollateral, uint256 amountDSCToBurn) external {
            burnOurDSC(amountDSCToBurn);
            // redeemCollateral already checks health factor
            redeemCollateral(tokenCollateralContract, amountCollateral);
    }

    /**
     * @notice You can partially liquidate a user.
     * @notice You will get a liquidation reward for liquidate unhealthy user founds.
     * @param collateralToken The address of the collateral token to liquidate.
     * @param user The address of the user to liquidate.
     * @param debtToCover The amount of DSC to burn to cover the debt.
     */
    function liquidateUser(address collateralToken, address user, uint256 debtToCover) external
        nonReentrant moreThanZero(debtToCover){
        //Checks
        uint256 startingUserHealthFactor = _userHealthFactor(user);
        if(startingUserHealthFactor >= MIN_HEALTH_FACTOR){
            revert DSCEngine__UserHealthFactorOk();
        }
        // Calculate the values to redeem
        uint256 tokenAmountFromDebtToCover = getTokenAmountFromUsd(collateralToken, debtToCover);
        uint256 bonusCollateralReward = (tokenAmountFromDebtToCover * LIQUIDATION_REWARD_BONUS) / LIQUIDATION_PRESCISION ;
        uint256 totalCollateralValue = tokenAmountFromDebtToCover + bonusCollateralReward;
        // Effects: Redeem & Burn
        _redeemCollateral(collateralToken,  totalCollateralValue, user, msg.sender);
        _burnDsc(debtToCover, user, msg.sender);
        
        uint256 endingUserHealthFactor = _userHealthFactor(user);
        if(endingUserHealthFactor <= startingUserHealthFactor ){
            revert DSCEngine__UserHealthFactorNotImproved();
        }
        _revertIfHealthFactorIsBroken(msg.sender);
    }


    // Private & Internal Functions //
    /**
     * @dev Low-level internal function, dont call directly because it breaks all General Health Factor.
     * @param amountDscToBurn The amount of DSC to burn.
     * @param forTheBenefitOf The address of the user that will benefit from the burn.
     * @param dscFromUser The address of the user that will burn the DSC.
     */
    function _burnDsc(uint256 amountDscToBurn, address forTheBenefitOf, address dscFromUser) private{
        s_trackDSCMinted[forTheBenefitOf] -= amountDscToBurn;
        // transfer the amount temporaly to Engine
        bool success = i_ourStableCoin.transferFrom(dscFromUser,address(this), amountDscToBurn);
        if (!success) {
            revert DSCEngine__TransferFailed();
        }
        i_ourStableCoin.burn(amountDscToBurn);
    }

    /**
     * @dev Low-level internal function to redeem collateral.
     * @param tokenCollateralContract The address of the collateral token.
     * @param amountCollateral The amount of collateral to redeem.
     * @param from The address to redeem from.
     * @param to The address to redeem to.
     */
    function _redeemCollateral(address tokenCollateralContract, uint256 amountCollateral,
     address from, address to) private {
            // if there is less than balance an automatic overflow will triger and revert TX
            s_collateralDeposited[from][tokenCollateralContract] -= amountCollateral;
            emit CollateralRedeemed(from, to, tokenCollateralContract, amountCollateral);
            // we should burn DSC first
            bool success = IERC20(tokenCollateralContract).transfer(to, amountCollateral);
            if (!success) {
                revert DSCEngine__TransferFailed();
            }
    }

    /**
     * @notice returns the user account values in USD of minted tokens and collateral.
     * @param user The address of the user.
     * @return totalDSCMinted The total DSC minted by the user.
     * @return totalCollateralValueInUsd The total collateral value in USD of the user.
     */
    function _getUserAccountValueInfo(address user) private view returns (uint256 totalDSCMinted, uint256 totalCollateralValueInUsd) {
        totalDSCMinted = s_trackDSCMinted[user];
        // total collateral Value deposited
        totalCollateralValueInUsd = getAccountCollateralValue(user);
        return (totalDSCMinted, totalCollateralValueInUsd);
    }

    /**
     * @notice Returns the health factor of the user.
     * @param user The address of the user.
     * @return The health factor of the user.
     */
    function _userHealthFactor(address user) private view returns (uint256) {
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = _getUserAccountValueInfo(user);
        return _calculateHealthFactor(totalDscMinted, collateralValueInUsd);
    }

    /**
     * @notice Return how close to liquidation a user is. If user goes below 1, they can get liquidated.
     * @param totalDSCMinted The total DSC minted by the user.
     * @param totalCollateralValue The total collateral value in USD of the user.
     * @return The health factor of the user.
     */
    function _calculateHealthFactor(uint256 totalDSCMinted, uint256 totalCollateralValue) internal pure returns (uint256){
        //avoids divide by 0
        if(totalDSCMinted == 0 ){
            return type(uint256).max;
        }
        // you need an 100% liquidation extra to avoid liquidation
        uint256 collateralAdjutedForThreshold = (totalCollateralValue * LIQUIDATION_THRESHOLD)/LIQUIDATION_PRESCISION;
        return (collateralAdjutedForThreshold * LIQUIDATION_PRESCISION) / totalDSCMinted;
    }

    /**
     * @notice Trigers the revert action when MIN health factor is broken.
     * @param user The address of the user.
     */
    function _revertIfHealthFactorIsBroken(address user) private view {
        uint256 healthFactor = _userHealthFactor(user);
        if (healthFactor < MIN_HEALTH_FACTOR){
            revert DSCEngine__UserBrokeHealthFactor(user, healthFactor);
        }

    }


    // Public & External View & Pure Functions //
    /**
     * @notice Calculates the health factor of the user.
     * @param totalDscMinted The total DSC minted by the user.
     * @param collateralValueInUsd The total collateral value in USD of the user.
     * @return The health factor of the user.
     */
    function calculateHealthFactor(uint256 totalDscMinted, uint256 collateralValueInUsd)
        external pure returns (uint256){
        return _calculateHealthFactor(totalDscMinted, collateralValueInUsd);
    }

    /**
     * @notice  Iterates s_collateralDeposited by the user to obtain the total collateral value in USD.
     * @param user The address of the user.
     * @return totalCollateralValue The total collateral value in USD of the user.
     */
    function getAccountCollateralValue(address user) public view returns (uint256 totalCollateralValue) {
        totalCollateralValue = 0;
        for (uint256 i = 0; i < s_collateralTokens.length; i++) {
            address token = s_collateralTokens[i];
            uint256 amount = s_collateralDeposited[user][token];
            totalCollateralValue += getUsdValue(token, amount);
        }

        return totalCollateralValue;
    }
    
    /**
     * @notice Get ChainLink oracle price of a token in USD and calculate the price.
     * @param token The address of the token.
     * @param amount The amount of the token.
     * @return totalUsdlValue The total value in USD of the token.
     */
    function getUsdValue(address token, uint256 amount) public view returns (uint256 totalUsdlValue) {
        AggregatorV3Interface priceFeed = AggregatorV3Interface(s_priceFeeds[token]);
        
        //(,int256 price,,,) = priceFeed.latestRoundData();
        (,int256 price,,,) = priceFeed.checkStaleHaltLatestRoundData(); // from our Oracle Library
        
        // 1 ETH = 4000 USD
        // The returned value from Chainlink will be 4000 * 1e8
        // Most USD pairs have 8 decimals, so we will just pretend they all do
        // We want to have everything in terms of WEI, so we add 10 zeros at the end
        return ((uint256(price) * ADDITIONAL_FEED_PRECISION) * amount) / PRECISION;
    }

    /**
     * @notice Gets the value on ETH/BTC for a given quantity of USD.
     * @param collateralToken The address of the collateral token.
     * @param debtToCoverInUsd The amount of debt to cover in USD.
     * @return amount The amount of the collateral token.
     */
    function getTokenAmountFromUsd(address collateralToken, uint256 debtToCoverInUsd ) public 
        view returns (uint256 amount) {
        
        AggregatorV3Interface priceFeed = AggregatorV3Interface(s_priceFeeds[collateralToken]);

        //(,int256 price,,,) = priceFeed.latestRoundData();
        (,int256 price,,,) = priceFeed.checkStaleHaltLatestRoundData(); // from our Oracle Library
        
        // ( $100e18 *1e18 )  / ( $4000e8 * 1e10 )
        return (debtToCoverInUsd * PRECISION) / ((uint256(price) * ADDITIONAL_FEED_PRECISION));
    }

    function getCollateralBalanceOfUser(address user, address token) public view returns (uint256) {
        return s_collateralDeposited[user][token];
    }
   
   function getCollateralTokenPriceFeed(address token) external view returns (address) {
        return s_priceFeeds[token];
    }
        
    function getUserAccountValueInfo(address user) external view returns (uint256 totalDSCMinted, uint256 totalCollateralValueinUsd){
        return _getUserAccountValueInfo(user);
    }

    function getUserHealthFactor(address user) external view returns (uint256){
        return _userHealthFactor(user);
    }

    function getCollateralTokens() external view returns (address[] memory){
        return s_collateralTokens;
    }

    function getMinHealthFactor() external pure returns (uint256){
        return MIN_HEALTH_FACTOR;
    }

    function getLiquidationThreshold() external pure returns (uint256){
        return LIQUIDATION_THRESHOLD;
    }

    function getAdditionalFeedPrecision() external pure returns (uint256){
        return ADDITIONAL_FEED_PRECISION;
    }

    function getPrecision() external pure returns (uint256){
        return PRECISION;
    }

}