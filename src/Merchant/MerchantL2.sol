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

    MerchantController public controller;
    ExclusiveDutchOrderReactor public reactor;

    constructor(address _localUsdc, address _socketGateway, uint32 bungeeAcrossRoute)
        MerchantBase(_localUsdc, _socketGateway, bungeeAcrossRoute)
    {}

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

    function mintAndSell(
        address asset,
        uint256 mintNonce,
        uint256 amount,
        uint256 expiration,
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
        if (output.token != address(asset)) revert InvalidOrderOutputToken();

        // Mint the tokens
        controller.mint(asset, mintNonce, amount, expiration, mintAttestation);

        // Approve the reactor to spend the tokens
        IERC20(asset).approve(address(reactor), amount);

        // Execute the order
        SignedOrder memory signedOrder = SignedOrder(abi.encode(exclusiveDutchOrder), userSig);
        reactor.execute(signedOrder);
    }

    function buyAndBurn(
        address asset,
        uint256 amount,
        bytes memory order,
        bytes memory orderAttestation,
        bytes memory userSig
    ) external onlyRole(EXECUTOR_ROLE) {
        ExclusiveDutchOrder memory exclusiveDutchOrder = abi.decode(order, (ExclusiveDutchOrder));

        // Validate the order
        _validateOrder(exclusiveDutchOrder, orderAttestation);

        // Validate the input token
        DutchInput memory input = exclusiveDutchOrder.input;
        if (address(input.token) != address(asset)) revert InvalidOrderInputToken();

        // Validate the output token
        DutchOutput memory output = exclusiveDutchOrder.outputs[0];
        if (output.token != address(localUsdc)) revert InvalidOrderOutputToken();

        // Approve the reactor to spend the tokens
        localUsdc.approve(address(reactor), output.startAmount);

        // Execute the order
        SignedOrder memory signedOrder = SignedOrder(abi.encode(exclusiveDutchOrder), userSig);
        reactor.execute(signedOrder);

        // Burn the tokens
        controller.burn(asset, amount);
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

        _validateOrderAttestation(order, orderAttestation);
    }

    function _validateOrderAttestation(ExclusiveDutchOrder memory order, bytes memory signature) internal view {
        bytes32 digest = ExclusiveDutchOrderLib.hash(order);
        address signer = ECDSA.recover(digest, signature);

        _checkRole(WITNESS_ROLE, signer);
    }
}
