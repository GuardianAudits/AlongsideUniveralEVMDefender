pragma solidity ^0.8.20;

import {console} from "forge-std/console.sol";
import {UniversalTestsBase} from "test/UniversalTestsBase.sol";
import {MerchantL2, MerchantBase} from "src/Merchant/MerchantL2.sol";
import {NoncesUpgradeable} from "src/libs/NoncesUpgradeable.sol";
import {USDC_BASE, USDC_MAINNET, USDC_ARBITRUM, WETH_MAINNET, WETH_BASE} from "script/Config.sol";

import {MessageHashUtils} from "openzeppelin-contracts/utils/cryptography/MessageHashUtils.sol";
import {EIP712} from "openzeppelin-contracts/utils/cryptography/EIP712.sol";
/*
- Try to bridge below allowed slippage
- Try to bridge to a non-whitelisted chain
- Try to bridge through a non-whitelisted protocol
- Try to bridge to a non-whitelisted destination
*/

abstract contract MerchantBaseTests is UniversalTestsBase {
    address constant DAI_MAINNET = 0x6B175474E89094C44Da98b954EedeAC495271d0F;
    address constant DAI_BASE = 0x50c5725949A6F0c72E6C4a641F24049A917DB0Cb;

    bytes internal constant BRIDGE_TYPE = abi.encodePacked("Bridge(bytes gatewayCall,uint256 nonce)");
    bytes32 public constant BRIDGE_TYPE_HASH = keccak256(BRIDGE_TYPE);

    address activeMerchant;
    address destinationMerchant;
    uint256 toChain;
    uint32 acrossRouteId;

    function test_bridge_across_built() public {
        uint256 amount = 90_000 * 1e6;
        uint256 fee = 10 * 1e6;

        uint256 nonce = 0;

        bytes memory gatewayCall = _buildGatewayCall(
            acrossRouteId, // routeId
            activeMerchant, // sender
            destinationMerchant, // receiver
            _getUSDC(block.chainid), // inputToken
            _getUSDC(toChain), // outputToken
            amount, // inputAmount
            amount - fee, // outputAmount
            toChain, // toChainId
            fee, // bridgeFee
            uint32(block.timestamp), // quoteTimestamp
            uint32(block.timestamp + 1 days) // fillDeadline
        );

        _callGateway(activeMerchant, nonce, gatewayCall);
    }

    function test_bridge_across_built_nonce_replay() public {
        uint256 amount = 90_000 * 1e6;
        uint256 fee = 10 * 1e6;

        uint256 nonce = 0;

        bytes memory gatewayCall = _buildGatewayCall(
            acrossRouteId, // routeId
            activeMerchant, // sender
            destinationMerchant, // receiver
            _getUSDC(block.chainid), // inputToken
            _getUSDC(toChain), // outputToken
            amount, // inputAmount
            amount - fee, // outputAmount
            toChain, // toChainId
            fee, // bridgeFee
            uint32(block.timestamp), // quoteTimestamp
            uint32(block.timestamp + 1 days) // fillDeadline
        );

        assertFalse(MerchantBase(activeMerchant).isNonceUsed(WITNESS, nonce), "Nonce should not be used");

        _callGateway(activeMerchant, nonce, gatewayCall);

        assertTrue(MerchantBase(activeMerchant).isNonceUsed(WITNESS, nonce), "Nonce should be used");

        _callGatewayRevert(activeMerchant, nonce, gatewayCall, NoncesUpgradeable.NonceUsed.selector);
    }

    function test_bridge_across_built_unsupported_route() public {
        uint256 amount = 90_000 * 1e6;
        uint256 fee = 10 * 1e6;
        uint256 nonce = 0;

        bytes memory gatewayCall = _buildGatewayCall(
            410, // routeId
            activeMerchant, // sender
            destinationMerchant, // receiver
            _getUSDC(block.chainid), // inputToken
            _getUSDC(toChain), // outputToken
            amount, // inputAmount
            amount - fee, // outputAmount
            toChain, // toChainId
            fee, // bridgeFee
            uint32(block.timestamp), // quoteTimestamp
            uint32(block.timestamp + 1 days) // fillDeadline
        );

        _callGatewayRevert(
            activeMerchant, nonce, gatewayCall, abi.encodeWithSelector(MerchantBase.UnsupportedRoute.selector, 410)
        );
    }

    function test_bridge_across_built_unsupported_input_token() public {
        uint256 amount = 90_000 * 1e6;
        uint256 fee = 10 * 1e6;
        uint256 nonce = 0;

        bytes memory gatewayCall = _buildGatewayCall(
            acrossRouteId, // routeId
            activeMerchant, // sender
            destinationMerchant, // receiver
            WETH_BASE, // inputToken
            _getUSDC(toChain), // outputToken
            amount, // inputAmount
            amount - fee, // outputAmount
            toChain, // toChainId
            fee, // bridgeFee
            uint32(block.timestamp), // quoteTimestamp
            uint32(block.timestamp + 1 days) // fillDeadline
        );

        _callGatewayRevert(
            activeMerchant,
            nonce,
            gatewayCall,
            abi.encodeWithSelector(MerchantBase.InvalidInputToken.selector, WETH_BASE)
        );
    }

    function test_bridge_across_built_unsupported_output_token() public {
        uint256 amount = 90_000 * 1e6;
        uint256 fee = 10 * 1e6;
        uint256 nonce = 0;

        bytes memory gatewayCall = _buildGatewayCall(
            acrossRouteId, // routeId
            activeMerchant, // sender
            destinationMerchant, // receiver
            _getUSDC(block.chainid), // inputToken
            WETH_MAINNET, // outputToken
            amount, // inputAmount
            amount - fee, // outputAmount
            toChain, // toChainId
            fee, // bridgeFee
            uint32(block.timestamp), // quoteTimestamp
            uint32(block.timestamp + 1 days) // fillDeadline
        );

        _callGatewayRevert(
            activeMerchant,
            nonce,
            gatewayCall,
            abi.encodeWithSelector(MerchantBase.InvalidOutputToken.selector, WETH_MAINNET)
        );
    }

    function test_bridge_across_api() public {
        uint256 amount = 90_000 * 1e6;
        uint256 nonce = 0;

        bytes memory gatewayCall = _generateGatewayCall(
            block.chainid, toChain, _getUSDC(block.chainid), _getUSDC(toChain), amount, destinationMerchant
        );

        _callGateway(activeMerchant, nonce, gatewayCall);
    }

    function test_bridge_unsupported_chain_api() public {
        uint256 amount = 10_000 * 1e6;
        uint256 nonce = 0;

        bytes memory gatewayCall = _generateGatewayCall(
            block.chainid, 42161, _getUSDC(block.chainid), USDC_ARBITRUM, amount, destinationMerchant
        );

        _callGatewayRevert(
            activeMerchant, nonce, gatewayCall, abi.encodeWithSelector(MerchantBase.UnsupportedChain.selector, 42161)
        );
    }

    function test_bridge_invalid_receiver_api() public {
        uint256 amount = 10_000 * 1e6;
        uint256 nonce = 0;
        address wrongRecipient = makeAddr("WRONG RECIPIENT");
        bytes memory gatewayCall = _generateGatewayCall(
            block.chainid, toChain, _getUSDC(block.chainid), _getUSDC(toChain), amount, wrongRecipient
        );

        _callGatewayRevert(
            activeMerchant,
            nonce,
            gatewayCall,
            abi.encodeWithSelector(MerchantBase.InvalidReceiver.selector, wrongRecipient)
        );
    }

    function _callGateway(address merchant, uint256 nonce, bytes memory gatewayCall) internal {
        bytes memory signature = _signGatewayCall(merchant, nonce, gatewayCall);
        vm.prank(EXECUTOR);
        MerchantBase(merchant).bridgeBungee(gatewayCall, signature, nonce);
    }

    function _callGatewayRevert(address merchant, uint256 nonce, bytes memory gatewayCall, bytes4 errorSelector)
        internal
    {
        bytes memory signature = _signGatewayCall(merchant, nonce, gatewayCall);
        vm.prank(EXECUTOR);
        vm.expectRevert(errorSelector);
        MerchantBase(merchant).bridgeBungee(gatewayCall, signature, nonce);
    }

    function _callGatewayRevert(address merchant, uint256 nonce, bytes memory gatewayCall, bytes memory revertReason)
        internal
    {
        bytes memory signature = _signGatewayCall(merchant, nonce, gatewayCall);
        vm.prank(EXECUTOR);
        vm.expectRevert(revertReason);
        MerchantBase(merchant).bridgeBungee(gatewayCall, signature, nonce);
    }

    function _generateGatewayCall(
        uint256 fromChainId,
        uint256 toChainId,
        address fromToken,
        address toToken,
        uint256 fromAmount,
        address recipient
    ) internal returns (bytes memory) {
        string memory root = vm.projectRoot();
        string[] memory inputs = new string[](16);
        inputs[0] = "python3";
        inputs[1] = string.concat(root, "/test/Merchant/bungee.py");
        inputs[2] = "--from-chain-id";
        inputs[3] = vm.toString(fromChainId);
        inputs[4] = "--from-token-address";
        inputs[5] = vm.toString(fromToken);
        inputs[6] = "--to-chain-id";
        inputs[7] = vm.toString(toChainId);
        inputs[8] = "--to-token-address";
        inputs[9] = vm.toString(toToken);
        inputs[10] = "--from-amount";
        inputs[11] = vm.toString(fromAmount);
        inputs[12] = "--user-address";
        inputs[13] = vm.toString(activeMerchant);
        inputs[14] = "--recipient";
        inputs[15] = vm.toString(recipient);

        bytes memory result = vm.ffi(inputs);
        return result;
    }

    function _signGatewayCall(address merchant, uint256 nonce, bytes memory gatewayCall)
        internal
        view
        returns (bytes memory)
    {
        bytes32 digest = MerchantBase(merchant).hashBridgeCall(gatewayCall, nonce);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(WITNESS_KEY, digest);
        return abi.encodePacked(r, s, v);
    }

    function _buildGatewayCall(
        uint32 routeId,
        address sender,
        address receiver,
        address inputToken,
        address outputToken,
        uint256 inputAmount,
        uint256 outputAmount,
        uint256 toChainId,
        uint256 bridgeFee,
        uint32 quoteTimestamp,
        uint32 fillDeadline
    ) internal view returns (bytes memory) {
        MerchantBase.AcrossBridgeData memory data = MerchantBase.AcrossBridgeData({
            senderReceiverAddresses: _build2ItemArray(sender, receiver),
            inputOutputTokens: _build2ItemArray(inputToken, outputToken),
            outputAmountToChainIdArray: _build2ItemArray(outputAmount, toChainId),
            quoteAndDeadlineTimeStamps: _build2ItemU32Array(quoteTimestamp, fillDeadline),
            bridgeFee: bridgeFee,
            metadata: bytes32(0)
        });
        bytes memory acrossCall =
            abi.encodeWithSelector(merchantBase.ACROSS_ERC20_EXTERNAL_BRIDGE_FUNCTION_SELECTOR(), inputAmount, data);

        bytes memory gatewayCall = abi.encodePacked(uint32(routeId), acrossCall);
        return gatewayCall;
    }

    function _getUSDC(uint256 chain) internal pure returns (address) {
        if (chain == 1) {
            return USDC_MAINNET;
        } else if (chain == 8453) {
            return USDC_BASE;
        } else {
            return address(0);
        }
    }

    function _build2ItemArray(address item1, address item2) internal pure returns (address[] memory) {
        address[] memory array = new address[](2);
        array[0] = item1;
        array[1] = item2;
        return array;
    }

    function _build2ItemArray(uint256 item1, uint256 item2) internal pure returns (uint256[] memory) {
        uint256[] memory array = new uint256[](2);
        array[0] = item1;
        array[1] = item2;
        return array;
    }

    function _build2ItemU32Array(uint32 item1, uint32 item2) internal pure returns (uint32[] memory) {
        uint32[] memory array = new uint32[](2);
        array[0] = item1;
        array[1] = item2;
        return array;
    }
}

contract MerchantL2BaseLocalTest is MerchantBaseTests {
    function setUp() public {
        _deployAll();

        activeMerchant = address(merchantBase);
        destinationMerchant = WHITELISTED_DESTINATION;
        toChain = 1;
        acrossRouteId = 411;

        vm.warp(vm.unixTime());
        vm.chainId(8453);
    }
}

contract MerchantMainnetLocalTest is MerchantBaseTests {
    function setUp() public {
        _deployAll();

        activeMerchant = address(merchantMainnet);
        destinationMerchant = WHITELISTED_DESTINATION;
        toChain = 8453;
        acrossRouteId = 429;

        vm.warp(vm.unixTime());
        vm.chainId(1);
    }
}
