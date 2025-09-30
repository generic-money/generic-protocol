// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Test } from "forge-std/Test.sol";

import { OneInchSwapper, IOneInchAggregationRouterLike, IERC20, ISwapper } from "../../src/periphery/OneInchSwapper.sol";

abstract contract OneInchSwapperTest is Test {
    OneInchSwapper swapper;

    address router = makeAddr("router");
    address assetIn = makeAddr("assetIn");
    address assetOut = makeAddr("assetOut");
    uint256 amountIn = 1e18;
    uint256 minAmountOut = 1e18;
    uint256 amountOut = 1e18;
    address recipient = makeAddr("recipient");
    bytes swapperParams = abi.encode(OneInchSwapper.SwapperParams(makeAddr("executor"), 0, ""));

    function setUp() public virtual {
        swapper = new OneInchSwapper(IOneInchAggregationRouterLike(router));

        vm.mockCall(assetIn, abi.encodeWithSelector(IERC20.approve.selector), abi.encode(true));
        vm.mockCall(
            router, abi.encodeWithSelector(IOneInchAggregationRouterLike.swap.selector), abi.encode(amountOut, amountIn)
        );
    }
}

contract OneInchSwapper_Swap_Test is OneInchSwapperTest {
    function test_shouldRevert_whenAssetInIsZeroAddress() public {
        vm.expectRevert(OneInchSwapper.ZeroAddress.selector);
        swapper.swap(address(0), amountIn, assetOut, minAmountOut, recipient, swapperParams);
    }

    function test_shouldRevert_whenAssetOutIsZeroAddress() public {
        vm.expectRevert(OneInchSwapper.ZeroAddress.selector);
        swapper.swap(assetIn, amountIn, address(0), minAmountOut, recipient, swapperParams);
    }

    function test_shouldRevert_whenAssetInEqualsAssetOut() public {
        vm.expectRevert(OneInchSwapper.IdenticalAddresses.selector);
        swapper.swap(assetIn, amountIn, assetIn, minAmountOut, recipient, swapperParams);
    }

    function test_shouldRevert_whenAmountInIsZero() public {
        vm.expectRevert(OneInchSwapper.InsufficientInputAmount.selector);
        swapper.swap(assetIn, 0, assetOut, minAmountOut, recipient, swapperParams);
    }

    function test_shouldRevert_whenMinAmountOutIsZero() public {
        vm.expectRevert(OneInchSwapper.InsufficientOutputAmount.selector);
        swapper.swap(assetIn, amountIn, assetOut, 0, recipient, swapperParams);
    }

    function test_shouldRevert_whenExecutorIsZeroAddress() public {
        swapperParams = abi.encode(OneInchSwapper.SwapperParams(address(0), 0, ""));

        vm.expectRevert(OneInchSwapper.ZeroAddress.selector);
        swapper.swap(assetIn, amountIn, assetOut, minAmountOut, recipient, swapperParams);
    }

    function test_shouldApproveRouter() public {
        vm.expectCall(assetIn, abi.encodeWithSelector(IERC20.approve.selector, router, amountIn));

        swapper.swap(assetIn, amountIn, assetOut, minAmountOut, recipient, swapperParams);
    }

    function test_shouldCallRouterSwap() public {
        address executor = makeAddr("executor");
        uint256 flags = 420;
        bytes memory swapData = "swapData";
        swapperParams = abi.encode(OneInchSwapper.SwapperParams(executor, flags, swapData));

        vm.expectCall(
            router,
            abi.encodeWithSelector(
                IOneInchAggregationRouterLike.swap.selector,
                executor,
                IOneInchAggregationRouterLike.SwapDescription({
                    srcToken: assetIn,
                    dstToken: assetOut,
                    srcReceiver: payable(address(swapper)),
                    dstReceiver: payable(recipient),
                    amount: amountIn,
                    minReturnAmount: minAmountOut,
                    flags: flags
                }),
                swapData
            )
        );

        swapper.swap(assetIn, amountIn, assetOut, minAmountOut, recipient, swapperParams);
    }

    function test_shouldRevert_whenAmountOutIsLessThanMinAmountOut() public {
        vm.mockCall(
            router,
            abi.encodeWithSelector(IOneInchAggregationRouterLike.swap.selector),
            abi.encode(minAmountOut - 1, amountIn)
        );

        vm.expectRevert(OneInchSwapper.InsufficientOutputAmount.selector);
        swapper.swap(assetIn, amountIn, assetOut, minAmountOut, recipient, swapperParams);
    }

    function test_shouldRevert_whenAmountInNotEqualToSpentAmount() public {
        vm.mockCall(
            router,
            abi.encodeWithSelector(IOneInchAggregationRouterLike.swap.selector),
            abi.encode(amountOut, amountIn - 1)
        );

        vm.expectRevert(OneInchSwapper.PartialFill.selector);
        swapper.swap(assetIn, amountIn, assetOut, minAmountOut, recipient, swapperParams);
    }

    function test_shouldEmit_Swap() public {
        vm.expectEmit();
        emit ISwapper.Swap(assetIn, assetOut, amountIn, amountOut);

        swapper.swap(assetIn, amountIn, assetOut, minAmountOut, recipient, swapperParams);
    }

    function test_shouldReturnAmountOut() public {
        uint256 result = swapper.swap(assetIn, amountIn, assetOut, minAmountOut, recipient, swapperParams);
        assertEq(result, amountOut);
    }
}
