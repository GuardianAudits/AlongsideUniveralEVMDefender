// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {TestsBase, console2} from "test/TestsBase.sol";

import {DEV_MINTER, DEV_MINTER_KEY, DEV_BURNER, DEV_BURNER_KEY, DEV_WITNESS, DEV_WITNESS_KEY, Asset} from "script/Config.sol";

import {WrappedAsset} from "src/WrappedAssets/WrappedAsset.sol";

import {DutchInput, DutchOutput} from "UniswapX/src/lib/DutchOrderLib.sol";
import {ExclusiveDutchOrderLib, ExclusiveDutchOrder} from "UniswapX/src/lib/ExclusiveDutchOrderLib.sol";
import {OrderInfo, SignedOrder} from "UniswapX/src/base/ReactorStructs.sol";

import {IReactor} from "UniswapX/src/interfaces/IReactor.sol";
import {IValidationCallback} from "UniswapX/src/interfaces/IValidationCallback.sol";
import {ISignatureTransfer} from "permit2/src/interfaces/ISignatureTransfer.sol";

import {MessageHashUtils} from "openzeppelin-contracts/utils/cryptography/MessageHashUtils.sol";
import {PermitSignature} from "UniswapX/test/util/PermitSignature.sol";

import {ERC20} from "solmate/src/tokens/ERC20.sol";
import {ERC20Permit} from "openzeppelin-contracts/token/ERC20/extensions/ERC20Permit.sol";

contract UniversalExclusiveDutchReactorTest is TestsBase, PermitSignature {
    // bytes internal constant EXCLUSIVE_DUTCH_LIMIT_ORDER_TYPE = abi.encodePacked(
    //     "ExclusiveDutchOrder(",
    //     "OrderInfo info,",
    //     "uint256 decayStartTime,",
    //     "uint256 decayEndTime,",
    //     "address exclusiveFiller,",
    //     "uint256 exclusivityOverrideBps,",
    //     "address inputToken,",
    //     "uint256 inputStartAmount,",
    //     "uint256 inputEndAmount,",
    //     "DutchOutput[] outputs)"
    // );
    // bytes internal constant ORDER_TYPE = abi.encodePacked(
    //     EXCLUSIVE_DUTCH_LIMIT_ORDER_TYPE, DUTCH_OUTPUT_TYPE, ORDER_INFO_TYPE
    // );
    // bytes32 internal constant ORDER_TYPE_HASH = keccak256(ORDER_TYPE);
    // bytes internal constant ORDER_INFO_TYPE =
    //     "OrderInfo(address reactor,address swapper,uint256 nonce,uint256 deadline,address additionalValidationContract,bytes additionalValidationData)";
    // bytes32 internal constant ORDER_INFO_TYPE_HASH = keccak256(ORDER_INFO_TYPE);
    // bytes internal constant DUTCH_OUTPUT_TYPE =
    //     "DutchOutput(address token,uint256 startAmount,uint256 endAmount,address recipient)";
    // bytes32 internal constant DUTCH_OUTPUT_TYPE_HASH = keccak256(DUTCH_OUTPUT_TYPE);
    // bytes32 private constant USDC_PERMIT_TYPEHASH =
    //     0x6e71edae12b1b97f4d1f60370fef10105fa2faae0126114a169c64845d6126c9;
    // function test_usdc_swap_directApproval() public {
    //     WrappedAsset outputToken = WrappedAsset(assets[0].deployedAddress); //uSol
    //     // Give user 10,000 USDC
    //     deal(address(usdc), USER, 10_000 ether);
    //     // User gives USDC approval to permit 2 contract.
    //     vm.prank(USER);
    //     usdc.approve(address(permit2), type(uint256).max);
    //     // Create Order Info
    //     OrderInfo memory info = OrderInfo({
    //         reactor: IReactor(address(reactor)),
    //         swapper: USER,
    //         nonce: 1,
    //         deadline: block.timestamp + 10 minutes,
    //         additionalValidationContract: IValidationCallback(address(0)),
    //         additionalValidationData: abi.encodePacked()
    //     });
    //     // Create Order Token Input
    //     DutchInput memory input = DutchInput({
    //         token: ERC20(address(usdc)),
    //         startAmount: 1_000 * 1e6, // 1,000 USDC
    //         endAmount: 1_000 * 1e6 // Input amount will stay constant during the auction
    //     });
    //     // Create Order Token Output
    //     DutchOutput memory output = DutchOutput({
    //         token: address(outputToken),
    //         startAmount: 6.25 ether, // Aiming for a price of 160 USDC/uSOL
    //         endAmount: 6.25 ether - (6.25 ether * 2 / 100), // 2 % slippage
    //         recipient: USER
    //     });
    //     DutchOutput[] memory outputs = new DutchOutput[](1);
    //     outputs[0] = output;
    //     // Build Dutch Order
    //     ExclusiveDutchOrder memory order =
    //         ExclusiveDutchOrder({info: info, decayStartTime: 2 minutes, decayEndTime: 5 minutes, exclusiveFiller: address(0), exclusivityOverrideBps: 0, input: input, outputs: outputs});
    //     // Sign and Build Signed Order
    //     SignedOrder memory signed = SignedOrder(abi.encode(order), signOrder(USER_KEY, address(permit2), order));
    //     // Merchant mints tokens
    //     vm.startPrank(MINTER);
    //     uint256 expiration = block.timestamp + 10 days;
    //     WrappedAsset.Operation memory op = WrappedAsset.Operation({
    //         opType: WrappedAsset.OperationType.Mint,
    //         account: MINTER,
    //         amount: output.startAmount,
    //         expiration: expiration,
    //         nonce: outputToken.nonces(MINTER)
    //     });
    //     bytes32 digest = outputToken.hashOperation(op);
    //     bytes memory minterSig = _sign(MINTER_KEY, digest);
    //     bytes memory witnessSig = _sign(WITNESS_KEY, digest);
    //     outputToken.mint(output.startAmount, expiration, witnessSig);
    //     // Gives allowance to the reactor
    //     outputToken.approve(address(reactor), type(uint256).max);
    //     // Call reactor
    //     reactor.execute(signed);
    //     vm.stopPrank();
    // }
    // function test_usdc_swap_erc20PermitApproval() public {
    //     WrappedAsset outputToken = WrappedAsset(assets[0].deployedAddress); //uSol
    //     // Give user 10,000 USDC
    //     deal(address(usdc), USER, 10_000 ether);
    //     // User gives USDC approval to permit 2 contract through USDC permit.
    //     {
    //         uint256 nonce = usdc.nonces(USER);
    //         bytes32 structHash = keccak256(abi.encode(USDC_PERMIT_TYPEHASH, USER, address(permit2), type(uint256).max, nonce, block.timestamp + 5 days));
    //         bytes32 permitDigest = MessageHashUtils.toTypedDataHash(usdc.DOMAIN_SEPARATOR(), structHash);
    //         (uint8 v, bytes32 r, bytes32 s) = vm.sign(USER_KEY, permitDigest);
    //         usdc.permit(USER, address(permit2), type(uint256).max, block.timestamp + 5 days, v, r, s);
    //     }
    //     // Create Order Info
    //     OrderInfo memory info = OrderInfo({
    //         reactor: IReactor(address(reactor)),
    //         swapper: USER,
    //         nonce: 1,
    //         deadline: block.timestamp + 10 minutes,
    //         additionalValidationContract: IValidationCallback(address(0)),
    //         additionalValidationData: abi.encodePacked()
    //     });
    //     // Create Order Token Input
    //     DutchInput memory input = DutchInput({
    //         token: ERC20(address(usdc)),
    //         startAmount: 1_000 * 1e6, // 1,000 USDC
    //         endAmount: 1_000 * 1e6 // Input amount will stay constant during the auction
    //     });
    //     // Create Order Token Output
    //     DutchOutput memory output = DutchOutput({
    //         token: address(outputToken),
    //         startAmount: 6.25 ether, // Aiming for a price of 160 USDC/uSOL
    //         endAmount: 6.25 ether - (6.25 ether * 2 / 100), // 2 % slippage
    //         recipient: USER
    //     });
    //     DutchOutput[] memory outputs = new DutchOutput[](1);
    //     outputs[0] = output;
    //     // Build Dutch Order
    //     ExclusiveDutchOrder memory order =
    //         ExclusiveDutchOrder({info: info, decayStartTime: 2 minutes, decayEndTime: 5 minutes, exclusiveFiller: address(0), exclusivityOverrideBps: 0, input: input, outputs: outputs});
    //     // Sign and Build Signed Order
    //     SignedOrder memory signed = SignedOrder(abi.encode(order), signOrder(USER_KEY, address(permit2), order));
    //     // Merchant mints tokens
    //     vm.startPrank(MINTER);
    //     uint256 expiration = block.timestamp + 10 days;
    //     WrappedAsset.Operation memory op = WrappedAsset.Operation({
    //         opType: WrappedAsset.OperationType.Mint,
    //         account: MINTER,
    //         amount: output.startAmount,
    //         expiration: expiration,
    //         nonce: outputToken.nonces(MINTER)
    //     });
    //     bytes32 digest = outputToken.hashOperation(op);
    //     bytes memory minterSig = _sign(MINTER_KEY, digest);
    //     bytes memory witnessSig = _sign(WITNESS_KEY, digest);
    //     outputToken.mint(output.startAmount, expiration, witnessSig);
    //     // Gives allowance to the reactor
    //     outputToken.approve(address(reactor), type(uint256).max);
    //     // Call reactor
    //     reactor.execute(signed);
    //     vm.stopPrank();
    // }
    // function _hashOrder(ExclusiveDutchOrder memory order) internal pure returns (bytes32) {
    //     bytes32 outputHash = keccak256(
    //         abi.encode(
    //             DUTCH_OUTPUT_TYPE_HASH,
    //             order.outputs[0].token,
    //             order.outputs[0].startAmount,
    //             order.outputs[0].endAmount,
    //             order.outputs[0].recipient
    //         )
    //     );
    //     bytes32 infoHash = keccak256(
    //         abi.encode(
    //             ORDER_INFO_TYPE_HASH,
    //             order.info.reactor,
    //             order.info.swapper,
    //             order.info.nonce,
    //             order.info.deadline,
    //             order.info.additionalValidationContract,
    //             keccak256(order.info.additionalValidationData)
    //         )
    //     );
    //     return keccak256(
    //         abi.encode(
    //             ORDER_TYPE_HASH,
    //             infoHash,
    //             order.decayStartTime,
    //             order.decayEndTime,
    //             order.exclusiveFiller,
    //             order.exclusivityOverrideBps,
    //             order.input.token,
    //             order.input.startAmount,
    //             order.input.endAmount,
    //             outputHash
    //         )
    //     );
    // }
    // function _sign(uint256 key, bytes32 digest) internal pure returns (bytes memory) {
    //     (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, digest);
    //     return abi.encodePacked(r, s, v);
    // }
}
