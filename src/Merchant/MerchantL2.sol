pragma solidity ^0.8.20;

import {ECDSA} from "openzeppelin-contracts/utils/cryptography/ECDSA.sol";
import {Math} from "openzeppelin-contracts/utils/math/Math.sol";

import {IERC20} from "openzeppelin-contracts/token/ERC20/IERC20.sol";

import {MerchantBase} from "./MerchantBase.sol";
import {MerchantController} from "../WrappedAssets/MerchantController.sol";

import {ExclusiveDutchOrderReactor} from "UniswapX/src/reactors/ExclusiveDutchOrderReactor.sol";
import {
    ExclusiveDutchOrderLib,
    ExclusiveDutchOrder,
    DutchInput,
    DutchOutput
} from "UniswapX/src/lib/ExclusiveDutchOrderLib.sol";
import {SignedOrder} from "UniswapX/src/base/ReactorStructs.sol";

contract MerchantL2 is MerchantBase {
    using ECDSA for bytes32;

    error BridgeRelayFailed();
    error InvalidOrderInputToken();
    error InvalidOrderOutput();
    error InvalidOrderOutputToken();
    error NotMerchantController();

    bytes internal constant RELAY_BRIDGE_TYPE = abi.encodePacked("BridgeRelay(address destination,uint256 amount,uint256 deadline,uint256 nonce)");
    bytes32 public constant RELAY_BRIDGE_TYPE_HASH = keccak256(RELAY_BRIDGE_TYPE);
    
    bytes32 public constant SIGNER_ROLE = keccak256("SIGNER_ROLE");

    MerchantController public controller;
    ExclusiveDutchOrderReactor public reactor;

    constructor(address _localUsdc, address _socketGateway, uint32 bungeeAcrossRoute)
        MerchantBase(_localUsdc, _socketGateway, bungeeAcrossRoute)
    {}

    modifier onlyMerchantController() {
        if (msg.sender != address(controller)) revert NotMerchantController();
        _;
    }

    function initialize(
        address _controller,
        address _reactor,
        address[] memory actors,
        bytes32[] memory roles,
        uint256[] memory chainIds,
        address[] memory destinations,
        address[] memory usdc
    ) external initializer {
        if (_controller == address(0) || _reactor == address(0)) {
            revert ZeroAddress();
        }

        __MerchantBase_init(actors, roles, chainIds, destinations, usdc);

        controller = MerchantController(_controller);
        reactor = ExclusiveDutchOrderReactor(payable(_reactor));
    }

    function executeOrder(
        ExclusiveDutchOrder memory order,
        bytes memory merchantSig,
        bytes memory userSig
    ) external onlyMerchantController {
        // Approve the reactor to spend the tokens
        IERC20(order.outputs[0].token).approve(address(reactor), order.outputs[0].startAmount);

        _validateOrderAttestation(order, merchantSig, SIGNER_ROLE);

        // Execute the order
        SignedOrder memory signedOrder = SignedOrder(abi.encode(order), userSig);
        reactor.execute(signedOrder);
    }

    function bridgeRelay(address destination, bytes memory data, uint256 deadline, uint256 nonce, bytes memory merchantSig) external onlyMerchantController() {
        bytes32 digest = _hashTypedDataV4(keccak256(abi.encode(RELAY_BRIDGE_TYPE_HASH, destination, keccak256(data), deadline, nonce)));
        address merchant = ECDSA.recover(digest, merchantSig);
        
        _checkRole(SIGNER_ROLE, merchant);
        _useUnorderedNonce(merchant, nonce);

        (bool success, bytes memory returnData) = destination.call(data);
        if (!success) {
            revert BridgeRelayFailed();
        }
    }

    function setController(address _controller) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_controller == address(0)) revert ZeroAddress();

        controller = MerchantController(_controller);
    }

    function setReactor(address _reactor) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_reactor == address(0)) revert ZeroAddress();

        reactor = ExclusiveDutchOrderReactor(payable(_reactor));
    }


    function _validateOrderAttestation(ExclusiveDutchOrder memory order, bytes memory signature, bytes32 role) internal {
        bytes32 digest = ExclusiveDutchOrderLib.hash(order);
        address signer = ECDSA.recover(digest, signature);

        _checkRole(role, signer);
        _useUnorderedNonce(signer, order.info.nonce);
    }
}
