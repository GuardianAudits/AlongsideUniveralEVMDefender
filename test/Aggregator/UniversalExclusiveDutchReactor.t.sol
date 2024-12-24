// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {UniversalTestsBase} from "test/UniversalTestsBase.sol";

import {WrapFactory} from "src/WrappedAssets/WrapFactory.sol";
import {WrappedAsset} from "src/WrappedAssets/WrappedAsset.sol";

import {ExclusiveDutchOrderReactor} from "UniswapX/src/reactors/ExclusiveDutchOrderReactor.sol";
import {DutchInput, DutchOutput} from "UniswapX/src/lib/DutchOrderLib.sol";
import {ExclusiveDutchOrderLib, ExclusiveDutchOrder} from "UniswapX/src/lib/ExclusiveDutchOrderLib.sol";
import {OrderInfo, SignedOrder} from "UniswapX/src/base/ReactorStructs.sol";
import {OrderQuoter} from "UniswapX/src/lens/OrderQuoter.sol";

import {IPermit2} from "permit2/src/interfaces/IPermit2.sol";
import {IReactor} from "UniswapX/src/interfaces/IReactor.sol";
import {IValidationCallback} from "UniswapX/src/interfaces/IValidationCallback.sol";
import {ISignatureTransfer} from "permit2/src/interfaces/ISignatureTransfer.sol";

import {MessageHashUtils} from "openzeppelin-contracts/utils/cryptography/MessageHashUtils.sol";
import {PermitSignature} from "UniswapX/test/util/PermitSignature.sol";

import {ERC20} from "solmate/src/tokens/ERC20.sol";
import {ERC20Permit} from "openzeppelin-contracts/token/ERC20/extensions/ERC20Permit.sol";
import {ERC20Mock} from "openzeppelin-contracts/mocks/token/ERC20Mock.sol";

contract UniversalExclusiveDutchReactorTest is UniversalTestsBase {
    bytes internal constant EXCLUSIVE_DUTCH_LIMIT_ORDER_TYPE = abi.encodePacked(
        "ExclusiveDutchOrder(",
        "OrderInfo info,",
        "uint256 decayStartTime,",
        "uint256 decayEndTime,",
        "address exclusiveFiller,",
        "uint256 exclusivityOverrideBps,",
        "address inputToken,",
        "uint256 inputStartAmount,",
        "uint256 inputEndAmount,",
        "DutchOutput[] outputs)"
    );

    bytes internal constant ORDER_TYPE =
        abi.encodePacked(EXCLUSIVE_DUTCH_LIMIT_ORDER_TYPE, DUTCH_OUTPUT_TYPE, ORDER_INFO_TYPE);
    bytes32 internal constant ORDER_TYPE_HASH = keccak256(ORDER_TYPE);

    bytes internal constant ORDER_INFO_TYPE =
        "OrderInfo(address reactor,address swapper,uint256 nonce,uint256 deadline,address additionalValidationContract,bytes additionalValidationData)";
    bytes32 internal constant ORDER_INFO_TYPE_HASH = keccak256(ORDER_INFO_TYPE);

    bytes internal constant DUTCH_OUTPUT_TYPE =
        "DutchOutput(address token,uint256 startAmount,uint256 endAmount,address recipient)";
    bytes32 internal constant DUTCH_OUTPUT_TYPE_HASH = keccak256(DUTCH_OUTPUT_TYPE);

    bytes32 private constant USDC_PERMIT_TYPEHASH = 0x6e71edae12b1b97f4d1f60370fef10105fa2faae0126114a169c64845d6126c9;

    ERC20Mock asset;

    function setUp() public {
        _deployPermit2();
        _deployReactor();
        _deployQuoter();

        deployCodeTo("ERC20Mock.sol", USDC_BASE);
        vm.label(address(usdcBase), "Base USDC");

        asset = _deployMockERC20();
    }

    function test_usdc_swap_directApproval() public {
        uint256 usdcAmount = 10_000 ether;
        uint256 assetAmount = 6.25 ether;

        // Give user usdc amount
        deal(address(usdcBase), USER, usdcAmount);
        // Give the test contract the asset amount
        deal(address(asset), address(this), assetAmount);

        // User gives USDC approval to permit 2 contract.
        vm.prank(USER);
        usdcBase.approve(address(permit2), type(uint256).max);

        // Create Order Info
        OrderInfo memory info = OrderInfo({
            reactor: IReactor(address(reactor)),
            swapper: USER,
            nonce: 1,
            deadline: block.timestamp + 10 minutes,
            additionalValidationContract: IValidationCallback(address(0)),
            additionalValidationData: abi.encodePacked()
        });

        // Create Order Token Input
        DutchInput memory input = DutchInput({
            token: ERC20(address(usdcBase)),
            startAmount: usdcAmount, // 1,000 USDC
            endAmount: usdcAmount // Input amount will stay constant during the auction
        });

        // Create Order Token Output
        DutchOutput memory output = DutchOutput({
            token: address(asset),
            startAmount: assetAmount, // Aiming for a price of 160 USDC/uSOL
            endAmount: assetAmount - (assetAmount * 2 / 100), // 2 % slippage
            recipient: USER
        });
        DutchOutput[] memory outputs = new DutchOutput[](1);
        outputs[0] = output;

        // Build Dutch Order
        ExclusiveDutchOrder memory order = ExclusiveDutchOrder({
            info: info,
            decayStartTime: 2 minutes,
            decayEndTime: 5 minutes,
            exclusiveFiller: address(0),
            exclusivityOverrideBps: 0,
            input: input,
            outputs: outputs
        });

        // Sign and Build Signed Order
        SignedOrder memory signed = SignedOrder(abi.encode(order), signOrder(USER_KEY, address(permit2), order));

        // Gives allowance to the reactor
        asset.approve(address(reactor), type(uint256).max);

        // Call reactor
        reactor.execute(signed);
    }

    // function test_usdc_swap_erc20PermitApproval() public {
    //     uint256 usdcAmount = 10_000 ether;
    //     uint256 assetAmount = 6.25 ether;

    //     // Give user usdc amount
    //     deal(address(usdcBase), USER, usdcAmount);
    //     // Give the test contract the asset amount
    //     deal(address(asset), address(this), assetAmount);

    //     // User gives USDC approval to permit 2 contract through USDC permit.
    //     {
    //         uint256 nonce = usdc.nonces(USER);
    //         bytes32 structHash = keccak256(
    //             abi.encode(
    //                 USDC_PERMIT_TYPEHASH, USER, address(permit2), type(uint256).max, nonce, block.timestamp + 5 days
    //             )
    //         );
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
    //         token: ERC20(address(usdcBase)),
    //         startAmount: usdcAmount, // 1,000 USDC
    //         endAmount: usdcAmount // Input amount will stay constant during the auction
    //     });

    //     // Create Order Token Output
    //     DutchOutput memory output = DutchOutput({
    //         token: address(asset),
    //         startAmount: assetAmount, // Aiming for a price of 160 USDC/uSOL
    //         endAmount: assetAmount - (assetAmount * 2 / 100), // 2 % slippage
    //         recipient: USER
    //     });
    //     DutchOutput[] memory outputs = new DutchOutput[](1);
    //     outputs[0] = output;

    //     // Build Dutch Order
    //     ExclusiveDutchOrder memory order = ExclusiveDutchOrder({
    //         info: info,
    //         decayStartTime: 2 minutes,
    //         decayEndTime: 5 minutes,
    //         exclusiveFiller: address(0),
    //         exclusivityOverrideBps: 0,
    //         input: input,
    //         outputs: outputs
    //     });

    //     // Sign and Build Signed Order
    //     SignedOrder memory signed = SignedOrder(abi.encode(order), signOrder(USER_KEY, address(permit2), order));

    //     // Call reactor
    //     reactor.execute(signed);

    //     vm.stopPrank();
    // }
}
