// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import {Test, console} from "forge-std/Test.sol";
import {DSCEngine} from "src/DSCEngine.sol";
import {DeployDSC} from "../../script/DeployDSC.s.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {ERC20Mock} from "@openzeppelin/contracts/mocks/ERC20Mock.sol";
import {AggregatorV3Interface} from "lib/chainlink-brownie-contracts/contracts/src/v0.8/interfaces/AggregatorV3Interface.sol";
import {MockV3Aggregator} from "test/mocks/MockV3Aggregator.sol";
import {MockFailedMintDSC} from "test/mocks/MocksFailMintDSC.sol";
import {MockMoreDebtDSC} from "test/mocks/MockMoreDebtDSC.sol";

contract DSCEngineTest is Test {
    DeployDSC deployer;
    DecentralizedStableCoin dsc;
    DSCEngine dsce;
    HelperConfig config;
    address ethUSDPriceFeed;
    address btcUSDPriceFeed;
    address weth;

    uint256 amountCollateral = 10 ether;
    uint256 amountToMint = 100 ether;
    address public user = address(1);
    address public USER = makeAddr("user");

    uint256 public constant AMOUNT_COLLATERAL = 10e18;
    uint256 public constant STARTING_ERC20_BALANCE = 10 ether;
    uint256 public constant MIN_HEALTH_FACTOR = 1e18;

    uint256 public collateralToCover = 20 ether;
    address public LIQUIDATOR = makeAddr("liquidator");

    event CollateralLiquidated(
        address indexed liquidator,
        address indexed user,
        address indexed collateral,
        uint256 debtToCover,
        uint256 collateralLiquidated
    );

    // -------------------- SETUP --------------------
    function setUp() public {
        deployer = new DeployDSC();
        (dsc, dsce, config) = deployer.run();

        // Instead of creating new ones, extract from dsce
        (ethUSDPriceFeed, btcUSDPriceFeed, weth, , ) = config
            .activeNetworkConfig();

        // Now update using those actual feed addresses
        MockV3Aggregator(ethUSDPriceFeed).updateAnswer(2000e8);
        MockV3Aggregator(btcUSDPriceFeed).updateAnswer(30000e8);

        ERC20Mock(weth).mint(USER, STARTING_ERC20_BALANCE);
    }

    // -------------------- CONSTRUCTOR TESTS --------------------
    address[] public tokenAddresses;
    address[] public pricefeedAddresses;

    function testRevertsIfTokenLengthDoentMatchPriceFeeds() public {
        tokenAddresses.push(weth);
        pricefeedAddresses.push(ethUSDPriceFeed);
        pricefeedAddresses.push(btcUSDPriceFeed);

        vm.expectRevert(
            DSCEngine
                .DSCEngine__TokenAddressesAndPriceFeedAddressesMustBeTheSameLength
                .selector
        );
        new DSCEngine(tokenAddresses, pricefeedAddresses, address(dsc));
    }

    function testRevertsIfTokenNotAllowed() public {
        ERC20Mock randomToken = new ERC20Mock("RANDOM", "RND", USER, 100 ether);

        vm.startPrank(USER);
        randomToken.approve(address(dsce), amountCollateral);

        vm.expectRevert(DSCEngine.DSCEngine__TokenNotAllowed.selector);
        dsce.depositCollateral(address(randomToken), amountCollateral);

        vm.stopPrank();
    }

    // -------------------- PRICE TESTS --------------------
    function testGetUSDValue() public view {
        uint256 ethAmount = 15e18;

        (, int256 price, , , ) = AggregatorV3Interface(ethUSDPriceFeed)
            .latestRoundData();
        uint8 decimals = AggregatorV3Interface(ethUSDPriceFeed).decimals();

        uint256 expectedUSD = (uint256(price) * ethAmount) / (10 ** decimals);
        uint256 actualUSD = dsce.getUSDValue(weth, ethAmount);

        assertEq(actualUSD, expectedUSD);
    }

    function testGetTokenAmountFromUSD() public view {
        uint256 usdAmount = 100 ether;
        uint256 expectedWeth = 0.05 ether;
        uint256 actualWeth = dsce.getTokenAmountFromUSD(weth, usdAmount);
        assertEq(expectedWeth, actualWeth);
    }

    function testGetAccountInformationWhenEmpty() public view {
        (uint256 dscMinted, uint256 collateralValueInUSD) = dsce
            .getAccountInformation(USER);
        assertEq(dscMinted, 0);
        assertEq(collateralValueInUSD, 0);
    }

    // -------------------- MODIFIERS --------------------
    modifier depositedCollateral() {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
        _;
    }

    modifier depositedCollateralAndMintedDsc() {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), amountCollateral);

        dsce.depositCollateral(weth, amountCollateral);
        dsce.mintDSC(amountToMint);
        vm.stopPrank();
        _;
    }

    // -------------------- COLLATERAL DEPOSIT TESTS --------------------
    function testRevertsIfCollateralIsZero() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);

        vm.expectRevert(DSCEngine.DSCEngine__MustBeMoreThanZero.selector);
        dsce.depositCollateral(weth, 0);
        vm.stopPrank();
    }

    function testRevertsIfUnapprovedCollateral() public {
        ERC20Mock ranToken = new ERC20Mock(
            "RAN",
            "RAN",
            USER,
            AMOUNT_COLLATERAL
        );

        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__TokenNotAllowed.selector);
        dsce.depositCollateral(address(ranToken), AMOUNT_COLLATERAL);
    }

    function testCanDepositCollateralAndGetAccountInformation()
        public
        depositedCollateral
    {
        (uint256 totalDSCMinted, uint256 collateralValueInUSD) = dsce
            .getAccountInformation(USER);
        uint256 expectedTotalDSCMinted = 0;
        uint256 expectedDepositAmount = dsce.getTokenAmountFromUSD(
            weth,
            collateralValueInUSD
        );

        assertEq(totalDSCMinted, expectedTotalDSCMinted);
        assertEq(AMOUNT_COLLATERAL, expectedDepositAmount);
    }

    function testCanDepositCollateralWithoutMinting()
        public
        depositedCollateral
    {
        uint256 userBalance = dsc.balanceOf(user);
        assertEq(userBalance, 0);
    }

    function testDepositCollateralFailsIfNotAllowedToken() public {
        ERC20Mock notAllowedToken = new ERC20Mock(
            "Not Allowed",
            "NAT",
            USER,
            100 ether
        );

        vm.startPrank(USER);
        notAllowedToken.approve(address(dsce), 10 ether);

        vm.expectRevert(DSCEngine.DSCEngine__TokenNotAllowed.selector);
        dsce.depositCollateral(address(notAllowedToken), 10 ether);
        vm.stopPrank();
    }

    function testRevertsIfMintFails() public {
        // Arrange - Setup
        MockFailedMintDSC mockDsc = new MockFailedMintDSC();
        tokenAddresses = [weth];
        pricefeedAddresses = [ethUSDPriceFeed];
        address owner = msg.sender;
        vm.prank(owner);
        DSCEngine mockDsce = new DSCEngine(
            tokenAddresses,
            pricefeedAddresses,
            address(mockDsc)
        );
        mockDsc.transferOwnership(address(mockDsce));
        // Arrange - User
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(mockDsce), amountCollateral);

        vm.expectRevert(DSCEngine.DSCEngine__MintFailed.selector);
        mockDsce.depositCollateralAndMintDsc(
            weth,
            amountCollateral,
            amountToMint
        );
        vm.stopPrank();
    }

    function testRevertsWithUnapprovedCollateral() public {
        ERC20Mock randToken = new ERC20Mock("RAN", "RAN", user, 100e18);
        vm.startPrank(user);
        vm.expectRevert(
            abi.encodeWithSelector(
                DSCEngine.DSCEngine__TokenNotAllowed.selector,
                address(randToken)
            )
        );
        dsce.depositCollateral(address(randToken), amountCollateral);
        vm.stopPrank();
    }

    function testRevertsIfMintedDscBreaksHealthFactor() public {
        (, int256 price, , , ) = MockV3Aggregator(ethUSDPriceFeed)
            .latestRoundData();
        amountToMint =
            (amountCollateral *
                (uint256(price) * dsce.getAdditionalFeedPrecision())) /
            dsce.getPrecision();
        vm.startPrank(user);

        ERC20Mock(weth).mint(user, amountCollateral);
        ERC20Mock(weth).approve(address(dsce), amountCollateral);

        uint256 expectedHealthFactor = dsce.calculateHealthFactor(
            amountToMint,
            dsce.getUSDValue(weth, amountCollateral)
        );
        vm.expectRevert(
            abi.encodeWithSelector(
                DSCEngine.DSCEngine__BreaksHealthFactor.selector,
                expectedHealthFactor
            )
        );
        dsce.depositCollateralAndMintDsc(weth, amountCollateral, amountToMint);
        vm.stopPrank();
    }

    function testHealthFactorIsMaxWhenNoDscMinted() public view {
        uint256 healthFactor = dsce.getHealthFactor(USER);
        assertEq(healthFactor, type(uint256).max);
    }

    function testRevertsIfMintAmountZero() public depositedCollateral {
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__MustBeMoreThanZero.selector);
        dsce.mintDSC(0);
        vm.stopPrank();
    }

    // -------------------- MINTING TESTS --------------------
    function testDSCRevertsIfHealthFactorIsBroken() public depositedCollateral {
        vm.startPrank(USER);
        uint256 USDCollateralValue = dsce.getUSDValue(weth, AMOUNT_COLLATERAL);
        uint256 safeBorrow = USDCollateralValue / 2;
        uint256 unsafeBorrow = safeBorrow + 1e18;

        vm.expectRevert(
            abi.encodeWithSelector(
                DSCEngine.DSCEngine__BreaksHealthFactor.selector,
                999900009999000099
            )
        );
        dsce.mintDSC(unsafeBorrow);
        vm.stopPrank();
    }

    function testCanMintWithDepositedCollateral()
        public
        depositedCollateralAndMintedDsc
    {
        uint256 userBalance = dsc.balanceOf(USER);
        assertEq(userBalance, amountToMint);
    }

    function testCanMintWhenHealthFactorSafe() public depositedCollateral {
        vm.startPrank(USER);
        uint256 USDValue = dsce.getUSDValue(weth, AMOUNT_COLLATERAL);
        uint256 safeAmountToMint = USDValue / 2;

        dsce.mintDSC(safeAmountToMint);

        (uint256 totalDSCMinted, uint256 collateralValueInUSD) = dsce
            .getAccountInformation(USER);
        assertEq(totalDSCMinted, safeAmountToMint);
        assertEq(collateralValueInUSD, USDValue);
        vm.stopPrank();
    }

    function testMintDSCUpdatesBalances() public depositedCollateral {
        vm.startPrank(USER);
        uint256 collateralValueInUSD = dsce.getUSDValue(
            weth,
            AMOUNT_COLLATERAL
        );
        uint256 mintAmount = collateralValueInUSD / 2;
        dsce.mintDSC(mintAmount);

        uint256 userDSCBalance = dsc.balanceOf(USER);
        assertEq(userDSCBalance, mintAmount);

        uint256 totalSupply = dsc.totalSupply();
        assertEq(totalSupply, mintAmount);

        uint256 healthFactor = dsce.getHealthFactor(USER);
        assertGe(healthFactor, dsce.getMinHealthFactor());
        vm.stopPrank();
    }

    function testCannotMintMoreThanAllowed() public {
        uint256 overMintAmount = 20000 ether;

        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), amountCollateral);
        dsce.depositCollateral(weth, amountCollateral);

        uint256 expectedHealthFactor = 0.5e18;
        vm.expectRevert(
            abi.encodeWithSelector(
                DSCEngine.DSCEngine__BreaksHealthFactor.selector,
                expectedHealthFactor
            )
        );
        dsce.mintDSC(overMintAmount);
        vm.stopPrank();
    }

    function testMintDSCWorksWhenHealthy() public depositedCollateral {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        uint256 collateralValueUSD = dsce.getUSDValue(weth, AMOUNT_COLLATERAL);
        uint256 safeMintAmount = collateralValueUSD / 2;
        dsce.mintDSC(safeMintAmount);

        uint256 dscBalance = dsc.balanceOf(USER);
        assertEq(dscBalance, safeMintAmount);

        uint256 healthFactor = dsce.getHealthFactor(USER);
        assertGe(healthFactor, MIN_HEALTH_FACTOR);
        vm.stopPrank();
    }

    // -------------------- REDEEM TESTS --------------------
    function testRedeemCollateralRevertsIfZero() public {
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__MustBeMoreThanZero.selector);
        dsce.redeemCollateral(weth, 0);
        vm.stopPrank();
    }

    function testRedeemCollateralRevertsIfHealthFactorBroken()
        public
        depositedCollateral
    {
        vm.startPrank(USER);
        uint256 USDValue = dsce.getUSDValue(weth, AMOUNT_COLLATERAL);
        uint256 safeMintAmount = USDValue / 2;
        dsce.mintDSC(safeMintAmount);

        vm.expectRevert(
            abi.encodeWithSelector(
                DSCEngine.DSCEngine__BreaksHealthFactor.selector,
                0
            )
        );
        dsce.redeemCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    function testCanRedeemCollateralWhenHealthy() public depositedCollateral {
        vm.startPrank(USER);
        uint256 intitialUserBalance = ERC20Mock(weth).balanceOf(USER);
        uint256 initialDeposited = dsce.getCollateralBalanceOfUser(USER, weth);

        uint256 collateralValue = dsce.getUSDValue(weth, AMOUNT_COLLATERAL);
        uint256 safeMintAmount = collateralValue / 3;
        dsce.mintDSC(safeMintAmount);

        uint256 maxRedeemable = dsce.getCollateralBalanceOfUser(USER, weth);
        uint256 redeemAmount = maxRedeemable / 4;
        dsce.redeemCollateral(weth, redeemAmount);

        uint256 finalUserBalance = ERC20Mock(weth).balanceOf(USER);
        uint256 finalDeposited = dsce.getCollateralBalanceOfUser(USER, weth);

        assertEq(finalUserBalance, intitialUserBalance + redeemAmount);
        assertEq(finalDeposited, initialDeposited - redeemAmount);

        uint256 healthFactor = dsce.getHealthFactor(USER);
        assertGe(healthFactor, MIN_HEALTH_FACTOR);
        vm.stopPrank();
    }

    function testRedeemCollateralFailsIfHealthFactorBreaks() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);

        uint256 USDValue = dsce.getUSDValue(weth, AMOUNT_COLLATERAL);
        uint256 mintAmount = USDValue / 2;
        dsce.mintDSC(mintAmount);

        vm.expectRevert(
            abi.encodeWithSelector(
                DSCEngine.DSCEngine__BreaksHealthFactor.selector,
                0
            )
        );
        dsce.redeemCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    function testMustImproveHealthFactorOnLiquidation()
        public
        depositedCollateralAndMintedDsc
    {
        // Drop ETH price to make USER unsafe
        MockV3Aggregator(ethUSDPriceFeed).updateAnswer(15e8); // $15 per ETH

        // Liquidator setup
        ERC20Mock(weth).mint(LIQUIDATOR, collateralToCover);

        vm.startPrank(LIQUIDATOR);
        ERC20Mock(weth).approve(address(dsce), collateralToCover);

        dsce.depositCollateralAndMintDsc(weth, collateralToCover, amountToMint);
        vm.stopPrank();

        //Approve DSCEngine to pull DSC from liquidator
        vm.startPrank(LIQUIDATOR);
        dsc.approve(address(dsce), amountToMint);
        console.log("WETH in test:", address(weth));
        console.log("WETH in engine:", dsce.getCollateralTokens()[0]);
        console.log(
            "PriceFeed for WETH:",
            dsce.getCollateralTokenPriceFeed(address(weth))
        );

        // Perform liquidation
        dsce.liquidate(address(weth), USER, amountToMint);
        vm.stopPrank();

        // Assert health factor improved
        uint256 newHealthFactor = dsce.getHealthFactor(USER);
        assertGt(newHealthFactor, 1e18);
    }

    function testRedeemMaxCollateral() public depositedCollateralAndMintedDsc {
        vm.startPrank(USER);
        uint256 totalCollateral = dsce.getCollateralBalanceOfUser(USER, weth);
        uint256 maxRedeemable = totalCollateral / 2;
        dsce.redeemCollateral(weth, maxRedeemable);

        uint256 hf = dsce.getHealthFactor(USER);
        assertGe(hf, dsce.getMinHealthFactor());
        vm.stopPrank();
    }

    // -------------------- ACCOUNT VALUE TESTS --------------------
    function testGetAccountCollateralValueWorks() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        uint256 value = dsce.getAccountCollateralValue(USER);
        assertGt(value, 0);
        vm.stopPrank();
    }

    function testGetCollateralTokenPriceFeedReturnsCorrectAddress()
        public
        view
    {
        address feed = dsce.getCollateralTokenPriceFeed(weth);
        assertEq(feed, ethUSDPriceFeed);
    }

    function testGetCollateralTokensIncludesWeth() public view {
        address[] memory tokens = dsce.getCollateralTokens();
        bool found;
        for (uint256 i = 0; i < tokens.length; i++) {
            if (tokens[i] == weth) found = true;
        }
        assertTrue(found);
    }

    function testGettersReturnConstants() public view {
        assertEq(dsce.getAdditionalFeedPrecision(), 1e10);
        assertEq(dsce.getPrecision(), 1e18);
        assertEq(dsce.getLiquidationBonus(), 10);
        assertEq(dsce.getLiquidationThreshold(), 50);
        assertEq(dsce.getMinHealthFactor(), 1e18);
    }

    function testProtocolAlwaysHasMoreCollateralValueThanTotalSupply()
        public
        view
    {
        uint256 totalDscSupply = dsc.totalSupply();
        uint256 totalCollateralValue = dsce.getAccountCollateralValue(user);
        assertGe(totalCollateralValue, totalDscSupply);
    }

    // -------------------- BURN TESTS --------------------
    function testBurnDSCImprovesHealthFactor()
        public
        depositedCollateralAndMintedDsc
    {
        vm.startPrank(USER);
        dsc.approve(address(dsce), 50 ether);

        uint256 hfBefore = dsce.getHealthFactor(USER);
        dsce.burnDSC(50 ether);

        uint256 hfAfter = dsce.getHealthFactor(USER);
        assertGt(hfAfter, hfBefore);

        uint256 dscBalance = dsc.balanceOf(USER);
        assertEq(dscBalance, 50 ether);
        vm.stopPrank();
    }

    function testCanBurnMoreThanUserHas() public {
        vm.startPrank(USER);
        vm.expectRevert();
        dsce.burnDSC(1);
    }

    function testBurnDSCRevertsIfZero() public {
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__MustBeMoreThanZero.selector);
        dsce.burnDSC(0);
        vm.stopPrank();
    }

    function testBurnDSCRevertsIfTransferFails()
        public
        depositedCollateralAndMintedDsc
    {
        // Use prank to make transferFrom fail
        vm.startPrank(address(0xdead)); // someone with no allowance
        vm.expectRevert(DSCEngine.DSCEngine__TransferFailed.selector);
        dsce.burnDSC(1 ether);
        vm.stopPrank();
    }

    // -------------------- LIQUIDATION TESTS --------------------
    function testLiquidationRevertsIfHealthy()
        public
        depositedCollateralAndMintedDsc
    {
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__HealthFactorOK.selector);
        dsce.liquidate(weth, USER, 1 ether);
        vm.stopPrank();
    }
}
