pragma solidity ^0.8.20;

import {Math} from "openzeppelin-contracts/utils/math/Math.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {ECDSA} from "openzeppelin-contracts/utils/cryptography/ECDSA.sol";
import {EIP712Upgradeable} from "openzeppelin-contracts-upgradeable/utils/cryptography/EIP712Upgradeable.sol";
import {AccessControlUpgradeable} from "openzeppelin-contracts-upgradeable/access/AccessControlUpgradeable.sol";
import {UUPSUpgradeable} from "openzeppelin-contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {Initializable} from "openzeppelin-contracts-upgradeable/proxy/utils/Initializable.sol";

import {NoncesUpgradeable} from "src/libs/NoncesUpgradeable.sol";

abstract contract MerchantBase is
    Initializable,
    AccessControlUpgradeable,
    UUPSUpgradeable,
    EIP712Upgradeable,
    NoncesUpgradeable
{
    error BridgeFailed();
    error ExecutionFailed();
    error InvalidDestination(address destination);
    error InvalidFillDeadline(uint256 deadline);
    error InvalidLength();
    error InvalidNonce();
    error InvalidReceiver(address receiver);
    error InvalidReceivedAmount(uint256 amount);
    error InvalidSender(address sender);
    error InvalidInputToken(address token);
    error InvalidOutputToken(address token);
    error MaximumBridgeFee(uint256 fee);
    error MinimumOutputAmount(uint256 amount);
    error UnsupportedChain(uint256 chainId);
    error UnsupportedRoute(uint32 routeId);
    error UnsupportedRouteSelector(bytes4 selector);
    error ZeroAddress();

    struct ChainsData {
        bool whitelisted;
        address destination;
        address usdc;
    }

    struct AcrossBridgeData {
        address[] senderReceiverAddresses; // 0 - sender, 1 - receiver
        address[] inputOutputTokens; // 0 - input token, 1 - output token
        uint256[] outputAmountToChainIdArray; // 0 -output amount, 1 - tochainId
        uint32[] quoteAndDeadlineTimeStamps; // 0 - quoteTimestamp, 1 - fillDeadline
        uint256 bridgeFee; // incase of swap involved in the tx, bridgeFee is deducted from swapped amount
        bytes32 metadata;
    }

    bytes4 public constant ACROSS_ERC20_EXTERNAL_BRIDGE_FUNCTION_SELECTOR =
        bytes4(keccak256("bridgeERC20To(uint256,(address[],address[],uint256[],uint32[],uint256,bytes32))"));

    bytes internal constant BRIDGE_TYPE = abi.encodePacked("Bridge(bytes gatewayCall,uint256 nonce)");
    bytes32 public constant BRIDGE_TYPE_HASH = keccak256(BRIDGE_TYPE);

    bytes32 public constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");
    bytes32 public constant WITNESS_ROLE = keccak256("WITNESS_ROLE");

    uint256 public constant PERCENT_DENOMINATOR = 10_000;
    uint256 public constant MAX_BRIDGE_SLIPPAGE = 300; // 3%
    uint256 public constant BRIDGE_MAX_FILL_DEADLINE = 8 hours;

    uint32 private immutable BUNGEE_ACROSS_ROUTE;

    IERC20 public immutable localUsdc;
    address public immutable socketGateway;

    mapping(uint256 => ChainsData) public chainsData;

    constructor(address _localUsdc, address _socketGateway, uint32 bungeeAcrossRoute) {
        if (_localUsdc == address(0) || _socketGateway == address(0)) {
            revert ZeroAddress();
        }

        localUsdc = IERC20(_localUsdc);
        socketGateway = _socketGateway;
        BUNGEE_ACROSS_ROUTE = bungeeAcrossRoute;

        _disableInitializers();
    }

    function __MerchantBase_init(
        address[] memory actors,
        bytes32[] memory roles,
        uint256[] memory chainIds,
        address[] memory destinations,
        address[] memory usdc
    ) internal onlyInitializing {
        uint256 length = chainIds.length;
        if (length != destinations.length || length != usdc.length) revert InvalidLength();

        __AccessControl_init();
        __EIP712_init("Universal Merchant", "v1.1");

        uint256 actorsLength = actors.length;
        for (uint256 i = 0; i < actorsLength; i++) {
            _grantRole(roles[i], actors[i]);
        }

        for (uint256 i = 0; i < length; i++) {
            if (destinations[i] == address(0) || usdc[i] == address(0)) revert ZeroAddress();

            chainsData[chainIds[i]] = ChainsData({whitelisted: true, destination: destinations[i], usdc: usdc[i]});
        }
    }

    function withdrawTokens(address token, uint256 amount) external onlyRole(DEFAULT_ADMIN_ROLE) {
        IERC20(token).transfer(msg.sender, amount);
    }

    function setChainData(uint256 chainId, bool whitelisted, address destination, address usdc)
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
    {
        chainsData[chainId] = ChainsData({whitelisted: whitelisted, destination: destination, usdc: usdc});
    }

    /*
    Gateway call byte layout:
    [0:4] - Route id
    [4:8] - Function selector used in the fallback
    [8:] - padding + encoded function arguments
    */
    function bridgeBungee(bytes calldata gatewayCall, bytes memory attestationSig, uint256 nonce)
        external
        onlyRole(EXECUTOR_ROLE)
    {
        // Validate attestation of the gateway call and nonce
        bytes32 digest = _hashTypedDataV4(keccak256(abi.encode(BRIDGE_TYPE_HASH, keccak256(gatewayCall), nonce)));
        address witness = ECDSA.recover(digest, attestationSig);
        _validateWitnessAndNonce(witness, nonce);

        // Get the route id from the first 4 bytes of the gateway call and cast it to uint32
        uint32 routeId = uint32(bytes4(gatewayCall[0:4]));

        // Check that the route id belongs to a supported route
        if (routeId == BUNGEE_ACROSS_ROUTE) {
            // Decode the selector and route data from the gateway call
            (bytes4 selector, bytes memory routeData) = _decodeSelectorAndRouteData(gatewayCall);

            // Check that the selector matches the Across ERC20 external bridge function selector
            if (selector == ACROSS_ERC20_EXTERNAL_BRIDGE_FUNCTION_SELECTOR) {
                uint256 amount = _decodeAndValidateAcrossERC20(routeData);

                IERC20(localUsdc).approve(socketGateway, amount);

                // Call the socket gateway to bridge the tokens
                (bool success,) = socketGateway.call(gatewayCall);
                if (!success) revert BridgeFailed();
            } else {
                revert UnsupportedRouteSelector(selector);
            }
        } else {
            revert UnsupportedRoute(routeId);
        }
    }

    function execute(address to, uint256 value, bytes memory data) external onlyRole(DEFAULT_ADMIN_ROLE) {
        (bool success,) = to.call{value: value}(data);
        if (!success) revert ExecutionFailed();
    }

    function DOMAIN_SEPARATOR() external view returns (bytes32) {
        return _domainSeparatorV4();
    }

    function hashBridgeCall(bytes memory gatewayCall, uint256 nonce) external view returns (bytes32) {
        return _hashTypedDataV4(keccak256(abi.encode(BRIDGE_TYPE_HASH, keccak256(gatewayCall), nonce)));
    }

    function _validateWitnessAndNonce(address witness, uint256 nonce) internal {
        _checkRole(WITNESS_ROLE, witness);
        _useUnorderedNonce(witness, nonce);
    }

    function _validateBridgingData(
        address sender,
        address receiver,
        address inputToken,
        address outputToken,
        uint256 inputAmount,
        uint256 outputAmount,
        uint256 toChainId,
        uint32 fillDeadline,
        uint256 bridgeFee
    ) private view {
        ChainsData memory chainData = chainsData[toChainId];
        if (!chainData.whitelisted) revert UnsupportedChain(toChainId);
        if (sender != address(this)) revert InvalidSender(sender);
        if (receiver != chainData.destination) revert InvalidReceiver(receiver);
        if (inputToken != address(localUsdc)) revert InvalidInputToken(inputToken);
        if (outputToken != chainData.usdc) revert InvalidOutputToken(outputToken);
        if (outputAmount < inputAmount - Math.mulDiv(inputAmount, MAX_BRIDGE_SLIPPAGE, PERCENT_DENOMINATOR)) {
            revert MinimumOutputAmount(outputAmount);
        }
        if (fillDeadline > block.timestamp + BRIDGE_MAX_FILL_DEADLINE) revert InvalidFillDeadline(fillDeadline);
        if (bridgeFee > inputAmount - outputAmount) revert MaximumBridgeFee(bridgeFee);
    }

    function _decodeAndValidateAcrossERC20(bytes memory routeData) private view returns (uint256 amount) {
        AcrossBridgeData memory data;
        (amount, data) = abi.decode(routeData, (uint256, AcrossBridgeData));

        _validateBridgingData(
            data.senderReceiverAddresses[0],
            data.senderReceiverAddresses[1],
            data.inputOutputTokens[0],
            data.inputOutputTokens[1],
            amount,
            data.outputAmountToChainIdArray[0],
            data.outputAmountToChainIdArray[1],
            data.quoteAndDeadlineTimeStamps[1],
            data.bridgeFee
        );
    }

    function _decodeSelectorAndRouteData(bytes calldata gatewayCall)
        private
        pure
        returns (bytes4 selector, bytes memory routeData)
    {
        // Get the selector from bytes 4 to 8 of the gateway call
        selector = bytes4(gatewayCall[4:8]);

        // Get the route data from the remaining bytes of the gateway call
        routeData = gatewayCall[8:];
    }

    function _authorizeUpgrade(address newImplementation) internal override onlyRole(DEFAULT_ADMIN_ROLE) {}
}
