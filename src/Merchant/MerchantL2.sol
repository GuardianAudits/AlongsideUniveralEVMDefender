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

    error InvalidOrderInputToken();
    error InvalidOrderOutput();
    error InvalidOrderOutputToken();
    error NotMerchantController();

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
        address admin,
        address executor,
        uint256[] memory chainIds,
        address[] memory destinations,
        address[] memory usdc
    ) external initializer {
        if (_controller == address(0) || _reactor == address(0)) {
            revert ZeroAddress();
        }

        __MerchantBase_init(admin, executor, chainIds, destinations, usdc);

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

        address signer = _validateOrderAttestation(order, merchantSig, SIGNER_ROLE);
        _useUnorderedNonce(signer, order.info.nonce);

        // Execute the order
        SignedOrder memory signedOrder = SignedOrder(abi.encode(order), userSig);
        reactor.execute(signedOrder);
    }

    function mintAndSell(
        bytes memory order,
        bytes calldata mintAttestation,
        bytes memory orderAttestation,
        bytes memory userSig
    ) external onlyRole(EXECUTOR_ROLE) {
        ExclusiveDutchOrder memory exclusiveDutchOrder = abi.decode(order, (ExclusiveDutchOrder));

        // Validate the order
        _validateOrder(exclusiveDutchOrder, orderAttestation);

        // Validate the input token
        DutchInput memory input = exclusiveDutchOrder.input;
        if (address(input.token) != address(localUsdc)) revert InvalidOrderInputToken();

        // Validate the output token
        DutchOutput memory output = exclusiveDutchOrder.outputs[0];

        // Mint the tokens
        controller.mint(output.token, exclusiveDutchOrder.info.nonce, output.startAmount, exclusiveDutchOrder.info.deadline, mintAttestation);

        // Approve the reactor to spend the tokens
        IERC20(output.token).approve(address(reactor), output.startAmount);

        // Execute the order
        SignedOrder memory signedOrder = SignedOrder(abi.encode(exclusiveDutchOrder), userSig);
        reactor.execute(signedOrder);
    }

    function buyAndBurn(
        bytes memory order,
        bytes memory orderAttestation,
        bytes memory userSig
    ) external onlyRole(EXECUTOR_ROLE) {
        ExclusiveDutchOrder memory exclusiveDutchOrder = abi.decode(order, (ExclusiveDutchOrder));

        // Validate the order
        _validateOrder(exclusiveDutchOrder, orderAttestation);

        // Validate the input token
        DutchInput memory input = exclusiveDutchOrder.input;

        // Validate the output token
        DutchOutput memory output = exclusiveDutchOrder.outputs[0];
        if (output.token != address(localUsdc)) revert InvalidOrderOutputToken();

        // Approve the reactor to spend the tokens
        localUsdc.approve(address(reactor), output.startAmount);

        // Execute the order
        SignedOrder memory signedOrder = SignedOrder(abi.encode(exclusiveDutchOrder), userSig);
        reactor.execute(signedOrder);

        // Burn the tokens
        controller.burn(output.token, input.startAmount);
    }

    function setController(address _controller) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_controller == address(0)) revert ZeroAddress();

        controller = MerchantController(_controller);
    }

    function setReactor(address _reactor) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_reactor == address(0)) revert ZeroAddress();

        reactor = ExclusiveDutchOrderReactor(payable(_reactor));
    }

    function _validateOrder(ExclusiveDutchOrder memory order, bytes memory orderAttestation) internal view {
        if (order.outputs.length != 1) revert InvalidOrderOutput();

        _validateOrderAttestation(order, orderAttestation, WITNESS_ROLE);
    }

    function _validateOrderAttestation(ExclusiveDutchOrder memory order, bytes memory signature, bytes32 role) internal view returns (address) {
        bytes32 digest = ExclusiveDutchOrderLib.hash(order);
        address signer = ECDSA.recover(digest, signature);

        _checkRole(role, signer);

        return signer;
    }
}
