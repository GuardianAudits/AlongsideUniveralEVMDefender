# Universal Protocol

## Introduction
Universal is a wrapped asset protocol designed to enable trading for any token, on any chain, utilizing the same architecture underpinning many of crypto's most popular assets (wBTC, USDT, USDC).  

Underlying assets are secured in custody with a qualified custodian and can be minted in a near instant to the chain of the user's choice when the canonical asset has been verified to be held in reserves with the custodian.

The protocol supports two primary flows:

1. Buying uAssets: Users can sign an intent to purchase a uAsset on their preferred chain. This intent can be fulfilled by a Merchant - a permissioned actor who has the ability to mint new uAssets on the desired chain after locking the underlying collateral under custody.

2. Selling uAssets: Users can sign an intent to sell their uAsset holdings. This allows Merchants to burn the uAsset, which releases the underlying collateral from custody. The Merchant can then sell this collateral and provide a payment back to the user.

## Architecture
The protocol is designed to be modular and flexible, allowing for the addition of new chains and assets as needed. The core components of the protocol are:

- **Wrapped Assets**: ERC20 contract that represents a uAsset.
- **Merchant Controller**: A contract that manages the minting and burning of uAssets.
- **Merchant**: A trusted third party and permissioned actor represented by a smart wallet that has the ability to mint new uAssets on the desired chain after locking the underlying collateral under custody, and burn uAssets to release the underlying collateral from custody.
- **Uniswap X**: A decentralized exchange protocol that is used to trade uAssets for USDC by filling orders signed by users. Currently, we are using a fork with the exact same code as UniswapX deployed by us, this is because UniswapX is not supported on all chains yet.

## Universal Contracts

### WrappedAssets

The WrappedAssets contract is a standard ERC20 contract that represents a uAsset. Only the Merchant Controller can mint or burn uAssets.

The contract uses AccessControlDefaultAdminRulesUpgradeable library from OpenZeppelin to manage roles the only role being used at the moment is the RESPONDER_ROLE which is used to blacklist users in order to freeze their uAssets in the case of known bad actors, or security incidents.

### MerchantController

The MerchantController contract is the main entry point and coordinator for the protocol. It is responsible for managing the issuance and redemption process of uAssets, orchestrating the interaction between merchants, users, and the underlying uAsset contracts.

The MerchantController contract manages the issuance and redemption through a permissioned system of roles:

- MERCHANT_ROLE: Whitelisted MerchantL2 contracts
- WITNESS_ROLE: Addresses that can attest to valid trades
- RELAYER_ROLE: Addresses that can submit orders to the contract
- EXECUTOR_ROLE: Addresses that can perform administrative actions like resetting epochs
- RESPONDER_ROLE: Addresses that can pause merchants or witnesses in the event of an incident such as a private keys leak

Key features:

1. Mint Limits: The contract enforces per-epoch mint limits on Merchants and Witnesses to prevent excessive minting. Epochs last 8 hours and minted amounts within the current epoch are tracked in USD value with the help of the UniversalOracle contract.

2. Attestation: orders must be signed by Universal's attestation service (WITNESS_ROLE) with a non-used nonce for them to be valid.

3. Role-based access control with admin transfer delay.

4. Account pausing to prevent a witness or merchant from being able to mint or burn uAssets in the event of a security incident.

### UniversalOracle
The UniversalOracle contract is responsible for providing price feeds for the protocol. It acts as an abstraction layer over multiple price feed sources, currently supporting Chainlink oracles and manually updated price feeds, with incoming support for Pyth and TWAP oracles.

The oracle is used by the MerchantController to:
1. Calculate USD values of assets when minting/burning uAssets
2. Enforce mint limits to prevent excessive minting in a short time period
3. **Coming soon:** validate that trades are executed at fair market prices

## Merchant Contracts
Merchant contracts are permissioned contracts that act as a smart wallet for the Merchant. They are responsible for holding the funds for the Merchant in a more secure way than a regular hot wallet by allowing a defined set of wallets to only carry out authorized actions, while only allowing the Merchant's multisig to carry out privileged actions such as pulling funds from the contract.

Each merchant has a different set of MerchantL2 contracts on each of the L2 chains they operate on, and a MerchantL1 contract on Ethereum mainnet, currently there is no trading operations on Ethereum mainnet, therefore MerchantL1 is only used for rebalancing as described in the [Merchant Rebalancing](#merchant-rebalancing) section.

### MerchantBase
The MerchantBase contract is a base contract that contains the core logic for the Merchant contract, it's main purpose is to rebalance, meaning to bridge USDC funds between chains. It inherits from multiple OpenZeppelin contracts including AccessControlUpgradeable, UUPSUpgradeable, EIP712Upgradeable, and NoncesUpgradeable. The contract has the following key features:

1. Role-based access control with the following roles:
   - DEFAULT_ADMIN_ROLE: Can withdraw tokens and upgrade the implementation
   - EXECUTOR_ROLE: Can execute bridge transactions
   - WITNESS_ROLE: Can sign attestations for bridge transactions
   
2. Bridge functionality:
   - Supports bridging USDC tokens across chains via Socket's gateway
   - Currently integrated with Across Protocol bridge
   - Validates bridge parameters like slippage, deadlines, and fees
   - Uses EIP-712 signatures for secure attestation of bridge calls
   
3. Chain management:
   - Maintains a whitelist of supported chains
   - Stores destination addresses and USDC token addresses per chain
   - Validates that bridge transactions only go to supported destinations

4. Security features:
   - Uses unordered nonces to prevent replay attacks
   - Validates witness signatures before executing bridges
   - Enforces maximum bridge slippage of 3%
   - Limits bridge fill deadlines to 8 hours

5. Upgradeable design:
   - Uses UUPS proxy pattern
   - Only admin can upgrade the implementation
   - Uses OpenZeppelin's upgradeable contract variants

### MerchantL2

The MerchantL2 contract is a smart wallet contract that inherits from MerchantBase and enables secure trading of assets on L2 chains as well as bridging USDC to other chains per MerchantBase's logic. It has the following key features:

1. Order Execution: allows MerchantController to initiate the execution of a UniswapX ExclusiveDutchOrder that has been signed by both:
   - The user who wants to trade with the Merchant
   - An authorized Merchant signer (address with SIGNER_ROLE)

2. Access Control:
   - Only the MerchantController can initiate order execution through the executeOrder function
   - Only admin can update the controller and reactor addresses
   - Inherits MerchantBase's role system for additional security

3. Integration with UniswapX:
   - Uses ExclusiveDutchOrderReactor for executing trades
   - Validates order signatures and nonces before execution
   - Handles token approvals for the reactor

4. Security Features:
   - Validates all order parameters and signatures
   - Uses nonces to prevent replay attacks

The contract serves as a critical component in Universal's cross-chain infrastructure by enabling secure, permissioned trading of assets on L2 networks while maintaining tight controls over who can execute trades and what assets can be traded.

### MerchantL1

The MerchantL1 contract is a smart wallet contract that inherits from MerchantBase and enables depositing the USDC funds received from bridging as well as bridge USDC to other chains per MerchantBase's logic.

## Primary Flows:
### Buying uAssets
1. User signs a ExclusiveDutchOrder as an intent to purchase a uAsset on their preferred chain in exchange for X amount of USDC.
2. The relayer receives the order and signs it with an address holding the WITNESS_ROLE in MerchantController.
3. The relayer submits the order to the Merchant off-chain infrastructure, the Merchant then validates the order and signs it with an address holding the SIGNER_ROLE in his MerchantL2 for the given chain.
4. The merchant then buys the underlying asset and locks it under custody.
5. The relayer validates that the assets are under custody.
6. The relayer now submits the order to the MerchantController, calling `mintAndSell` with the order and the 3 signatures.
7. The MerchantController validates:
   1. The order only contains one output token.
   2. The order input token is USDC (token paid by the user) and the output token is a valid whitelisted uAsset.
   3. The order is signed by an address holding the WITNESS_ROLE in MerchantController.
   4. The order has a valid nonce and marks the nonce as used for the witness.
   5. The order contains a valid exclusive filler (merchant) that holds the MERCHANT_ROLE in MerchantController.
8. The MerchantController mints the uAsset to the Merchant (exclusive filler) and calls the merchant's MerchantL2 to execute the order.
9. The MerchantL2 received the order and validates that it was signed by an address holding the SIGNER_ROLE in the MerchantL2 and marks the nonce as used for the signer.
10. The MerchantL2 then executes the order and sends the order to the UniswapX reactor effectively trading the minted uAsset for the USDC paid by the user.

### Selling uAssets
1. User signs a ExclusiveDutchOrder as an intent to sell their uAsset holdings in exchange for X amount of USDC.
2. The relayer receives the order and signs it with an address holding the WITNESS_ROLE in MerchantController.
3. The relayer submits the order to the Merchant off-chain infrastructure, the Merchant then validates the order and signs it with an address holding the SIGNER_ROLE in his MerchantL2 for the given chain.
4. The MerchantController validates:
   1. The order only contains one output token.
   2. The order input token is a valid whitelisted uAsset and the output token is USDC (token received by the user).
   3. The order is signed by an address holding the WITNESS_ROLE in MerchantController.
   4. The order has a valid nonce and marks the nonce as used for the witness.
   5. The order contains a valid exclusive filler (merchant) that holds the MERCHANT_ROLE in MerchantController.
5. The MerchantController calls the merchant's MerchantL2 to execute the order.
6. The MerchantL2 received the order and validates that it was signed by an address holding the SIGNER_ROLE in the MerchantL2 and marks the nonce as used for the signer.
7. The MerchantL2 then executes the order and sends the order to the UniswapX reactor effectively trading the user's uAsset for USDC.
8. The MerchantController burns the uAsset from the Merchant (exclusive filler).
9. The relayer validates that the uAsset was burned and releases the underlying asset from custody.
10. The merchant then sells the underlying asset.

### Merchant Rebalancing
Merchants need to hold USDC funds in order to buy and burn uAssets, and need USD funds in their Coinbase account to buy the underlying asset and mint the uAsset, so uAssets can always be collateralized 1:1 with their underlying asset. However, because trades can happen more frequently in one of the sides depending on the market conditions, the Merchant needs to rebalance the USDC and USD funds in order to be able to fill both sides of the trade.

Note that USDC can only be deposited/withdrawn from Coinbase to on-chain on Ethereum mainnet.

#### USDC to USD rebalancing
When a Merchat runs out of USD funds on his coinbase account, he needs to bridge the USDC funds from his MerchantL2 contract to his MerchantL1 contract through the MerchantBase logic. Once the funds are bridged, the Merchant can now deposit the USDC funds into the authorized Coinbase account.

The process is restricted on the Merchant's smart wallets so this can be safely done by a hot wallet without needing for the hot wallet to hold the funds. This brings several benefits:

1. Because the funds are in the contract, the hot wallet is not at risk of being drained by a private key leak.
2. The hot wallets that execute the rebalancing can be rotated without impacting Merchant's operations.

#### USD to USDC rebalancing
When a Merchant has more USD funds than needed to buy the underlying asset, he needs to withdraw the assets into his MerchantL1 contract and bridge the assets to his MerchantL2 contract on the desired chain.