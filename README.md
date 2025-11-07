Decentralized Stablecoin (DSC) — Foundry Project

Overview
- A minimal, over-collateralized, dollar-pegged stablecoin system.
- Collateral: Exogenous crypto assets (WETH, WBTC).
- Peg: Soft-pegged to USD (1 DSC ≈ $1).
- Stability: Algorithmic with health factor checks and liquidations.
- Oracles: Chainlink price feeds with stale data protection.

This repository contains the core contracts, deployment scripts, and tests (unit + invariant fuzzing) for a MakerDAO/Reflexer-inspired but simplified stablecoin system.

Key Contracts
1) DecentralizedStableCoin.sol
- ERC20Burnable, Ownable token representing the stablecoin (symbol: DSC).
- Only the DSCEngine contract (owner) can mint and burn.
- Name: "Decentralized StableCoin"; Symbol: "DSC"; Decimals: 18.

2) DSCEngine.sol
- Core protocol logic: deposit collateral, mint/burn DSC, redeem collateral, and liquidate unsafe positions.
- Supports multiple collateral assets (currently WETH and WBTC).
- Uses Chainlink price feeds (via OracleLib) to compute USD values.
- Enforces over-collateralization via a health factor check.

3) library/OracleLib.sol
- Wraps Chainlink AggregatorV3Interface with a stale-check guard.
- Reverts on stale prices if the last update is older than 3 hours, effectively freezing the protocol to avoid using unreliable data.

Design Parameters
- Precision constants: 1e18 used for math scaling.
- Additional feed precision: 1e10 (to scale 8-decimal Chainlink prices to 18 decimals).
- Liquidation threshold: 50% (collateral value is haircut by 50% for the health check).
- Minimum health factor: 1.0 (expressed as 1e18). If health factor < 1e18, the position is liquidatable.
- Liquidator bonus: 10% of the collateral value equivalent to the covered debt.

Health Factor
- Informally: how safe a position is relative to liquidation.
- Calculation:
  HF = (collateralUSD * liquidationThreshold / liquidationPrecision) * 1e18 / totalDscMinted
- With liquidationThreshold = 50 and liquidationPrecision = 100, the effective LTV limit is ~50%. HF must be >= 1e18 to be healthy.

Main Flows
- Deposit Collateral: depositCollateral(token, amount)
  Transfers approved collateral into the engine and records user balance.

- Mint DSC: mintDSC(amount)
  Mints DSC to the user if the position remains healthy after minting.

- Combined: depositCollateralAndMintDSC(token, collateralAmount, dscAmount)
  Convenience flow that deposits and mints in one transaction (a second variant exists as depositCollateralAndMintDsc with the same behavior).

- Burn DSC: burnDSC(amount)
  Burns user DSC (after approval) and revalidates health factor.

- Redeem Collateral: redeemCollateral(token, amount)
  Redeems collateral back to the user if the position remains healthy after redemption.

- Combined: redeemCollateralForDSC(token, collateralAmount, dscToBurn)
  Burns DSC and redeems collateral in one transaction.

- Liquidation: liquidate(collateralToken, user, debtToCover)
  Anyone can cover part/all of an undercollateralized user’s debt. The liquidator receives the corresponding collateral plus a 10% bonus.

Price Oracles
- Chainlink AggregatorV3Interface feeds for WETH/USD and WBTC/USD.
- OracleLib enforces a maximum staleness (3 hours). If a price is stale, operations depending on price will revert to protect the protocol.

Repository Structure
- src/
  - DecentralizedStableCoin.sol — ERC20 stablecoin
  - DSCEngine.sol — protocol core
  - library/OracleLib.sol — oracle protection wrapper
- script/
  - DeployDSC.s.sol — deployment script
  - HelperConfig.s.sol — network configuration for local/testnet
- test/
  - unit/DSCEngineTest.t.sol — unit tests
  - fuzz/
    - Handler.t.sol — fuzz handler driving stateful operations
    - Invarients.t.sol — invariant tests ensuring solvency and getter reliability
  - mocks/MockV3Aggregator.sol — Chainlink aggregator mock
- foundry.toml — Foundry configuration including invariant settings

Getting Started
Prerequisites
- Foundry (forge, cast). Install: curl -L https://foundry.paradigm.xyz | bash
  Then run: foundryup
- A Node provider URL (for testnet deploy), e.g., Sepolia.

Install
- Clone this repo and ensure submodules/deps are present (libs are already vendored under lib/). If needed, run:
  forge install

Build
- Compile contracts:
  forge build

Test
- Run all tests:
  forge test
- Run unit tests only:
  forge test --match-path test/unit/**
- Run fuzz + invariant tests (configured via foundry.toml):
  forge test --match-path test/fuzz/** -vvv

Local Development with Anvil
- Start a local chain in a separate terminal:
  anvil
- Deploy to Anvil (broadcasted):
  forge script script/DeployDSC.s.sol:DeployDSC \
    --rpc-url http://127.0.0.1:8545 \
    --broadcast \
    -vv

Notes:
- HelperConfig uses a default Anvil private key for local deployments; no extra env vars are needed for local testing.
- The deployment script deploys DSC, DSCEngine, and transfers DSC ownership to DSCEngine so only the engine can mint/burn.

Testnet Deployment (Sepolia)
- Export environment variables:
  export SEPOLIA_RPC_URL="https://..."
  export PRIVATE_KEY="0xYourPrivateKey"
- Deploy:
  forge script script/DeployDSC.s.sol:DeployDSC \
    --rpc-url "$SEPOLIA_RPC_URL" \
    --broadcast \
    --verify \
    -vv

Addresses used by HelperConfig on Sepolia
- Price Feeds:
  - ETH/USD: 0x694AA1769357215DE4FAC081bf1f309aDC325306
  - BTC/USD: 0x1b44F3514812d835EB1BDB0acB33d3fA3351Ee43
- Tokens (example test tokens):
  - WETH: 0xdd13E55209Fd76AfE204dBda4007C227904f0a81
  - WBTC: 0x8f3Cf7ad23Cd3CaDbD9735AFf958023239c6A063

Interacting (examples)
- Approve DSCEngine to pull collateral (WETH shown):
  cast send <WETH_ADDRESS> "approve(address,uint256)" <DSC_ENGINE_ADDRESS> 1000000000000000000 \
    --rpc-url <RPC> --private-key <PK>
- Deposit collateral:
  cast send <DSC_ENGINE_ADDRESS> "depositCollateral(address,uint256)" <WETH_ADDRESS> 1000000000000000000 \
    --rpc-url <RPC> --private-key <PK>
- Mint DSC:
  cast send <DSC_ENGINE_ADDRESS> "mintDSC(uint256)" 500000000000000000 \
    --rpc-url <RPC> --private-key <PK>

Testing Philosophy
- Unit tests validate core math and flows (deposit/mint/redeem/burn/liquidate) including health factor checks.
- Invariant tests assert protocol solvency and that view getters do not revert under fuzzed sequences of operations.
- Mocks are used for price feeds and ERC20 tokens in local contexts.

Security and Caveats
- Educational reference implementation; not audited. Do not use in production.
- Protocol halts on stale oracles by design to avoid operating on unreliable data.
- Liquidation economics assume the protocol is sufficiently over-collateralized. Extreme market conditions can lead to insolvency if assumptions are violated.

Common Errors
- DSCEngine__MustBeMoreThanZero: Provided amount is zero.
- DSCEngine__TokenNotAllowed: Collateral token not supported.
- DSCEngine__BreaksHealthFactor: Operation would push health factor below minimum.
- DSCEngine__HealthFactorOK: Liquidation attempted on a healthy position.
- OracleLib__StalePrice: Oracle data is stale; retry when feed updates.

License
- SPDX identifiers in files are MIT. Review each dependency’s license in lib/.

Credits
- Inspired by MakerDAO (DAI) and Reflexer (RAI). Uses OpenZeppelin contracts and Chainlink price feeds.
