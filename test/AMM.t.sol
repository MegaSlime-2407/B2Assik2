// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {TokenA} from "../src/TokenA.sol";
import {TokenB} from "../src/TokenB.sol";
import {AMM} from "../src/AMM.sol";

contract AMMTest is Test {
    event Swap(
        address indexed trader,
        address indexed tokenIn,
        uint256 amountIn,
        address indexed tokenOut,
        uint256 amountOut
    );
    TokenA internal tA;
    TokenB internal tB;
    IERC20 internal token0;
    IERC20 internal token1;
    AMM internal amm;

    address internal lp1 = address(0x1111);
    address internal lp2 = address(0x2222);
    address internal trader = address(0x3333);

    function setUp() public {
        tA = new TokenA();
        tB = new TokenB();
        (address a0, address a1) = address(tA) < address(tB) ? (address(tA), address(tB)) : (address(tB), address(tA));
        token0 = IERC20(a0);
        token1 = IERC20(a1);
        amm = new AMM(a0, a1);

        tA.mint(lp1, 1_000_000 ether);
        tB.mint(lp1, 1_000_000 ether);
        tA.mint(lp2, 1_000_000 ether);
        tB.mint(lp2, 1_000_000 ether);
        tA.mint(trader, 1_000_000 ether);
        tB.mint(trader, 1_000_000 ether);
    }

    function _addBoth(address u, uint256 a0, uint256 a1) internal {
        vm.startPrank(u);
        token0.approve(address(amm), type(uint256).max);
        token1.approve(address(amm), type(uint256).max);
        amm.addLiquidity(a0, a1, 0, 0);
        vm.stopPrank();
    }

    function test_AddLiquidityFirstProvider() public {
        vm.startPrank(lp1);
        token0.approve(address(amm), type(uint256).max);
        token1.approve(address(amm), type(uint256).max);
        uint256 liq = amm.addLiquidity(100 ether, 400 ether, 0, 0);
        vm.stopPrank();
        assertGt(liq, 0);
        assertEq(amm.reserve0(), token0.balanceOf(address(amm)));
        assertEq(amm.reserve1(), token1.balanceOf(address(amm)));
    }

    function test_AddLiquiditySecondProviderProportional() public {
        _addBoth(lp1, 100 ether, 400 ether);
        uint256 r0 = amm.reserve0();
        uint256 r1 = amm.reserve1();
        _addBoth(lp2, 50 ether, 200 ether);
        assertApproxEqRel(amm.reserve0(), r0 + 50 ether, 0.001e18);
        assertApproxEqRel(amm.reserve1(), r1 + 200 ether, 0.001e18);
    }

    function test_RemoveLiquidityPartial() public {
        _addBoth(lp1, 100 ether, 400 ether);
        uint256 liq = amm.lpToken().balanceOf(lp1);
        vm.startPrank(lp1);
        amm.lpToken().approve(address(amm), type(uint256).max);
        amm.removeLiquidity(liq / 2, 0, 0);
        vm.stopPrank();
        assertApproxEqRel(amm.lpToken().balanceOf(lp1), liq / 2, 0.01e18);
    }

    function test_RemoveLiquidityFull() public {
        _addBoth(lp1, 100 ether, 400 ether);
        uint256 liq = amm.lpToken().balanceOf(lp1);
        vm.startPrank(lp1);
        amm.lpToken().approve(address(amm), type(uint256).max);
        amm.removeLiquidity(liq, 0, 0);
        vm.stopPrank();
        assertEq(amm.lpToken().balanceOf(lp1), 0);
    }

    function test_RemoveLiquidityRevertsWhenMinTooHigh() public {
        _addBoth(lp1, 100 ether, 400 ether);
        uint256 liq = amm.lpToken().balanceOf(lp1);
        vm.startPrank(lp1);
        amm.lpToken().approve(address(amm), type(uint256).max);
        vm.expectRevert(bytes("AMM: slippage rm"));
        amm.removeLiquidity(liq, type(uint256).max, type(uint256).max);
        vm.stopPrank();
    }

    function test_SwapToken0ForToken1() public {
        _addBoth(lp1, 100 ether, 400 ether);
        uint256 kBefore = amm.k();
        address tin = address(token0);
        vm.startPrank(trader);
        IERC20(tin).approve(address(amm), type(uint256).max);
        uint256 out = amm.swap(tin, 10 ether, 0);
        vm.stopPrank();
        assertGt(out, 0);
        assertGe(amm.k(), kBefore);
    }

    function test_SwapToken1ForToken0() public {
        _addBoth(lp1, 100 ether, 400 ether);
        uint256 kBefore = amm.k();
        address tin = address(token1);
        vm.startPrank(trader);
        IERC20(tin).approve(address(amm), type(uint256).max);
        uint256 out = amm.swap(tin, 10 ether, 0);
        vm.stopPrank();
        assertGt(out, 0);
        assertGe(amm.k(), kBefore);
    }

    function test_GetAmountOutMatchesSwap() public {
        _addBoth(lp1, 100 ether, 400 ether);
        uint256 r0 = amm.reserve0();
        uint256 r1 = amm.reserve1();
        uint256 amountIn = 5 ether;
        uint256 expected = amm.getAmountOut(amountIn, r0, r1);
        vm.startPrank(trader);
        IERC20(address(token0)).approve(address(amm), type(uint256).max);
        uint256 got = amm.swap(address(token0), amountIn, 0);
        vm.stopPrank();
        assertEq(got, expected);
    }

    function test_SlippageRevertsWhenMinOutTooHigh() public {
        _addBoth(lp1, 100 ether, 400 ether);
        vm.startPrank(trader);
        IERC20(address(token0)).approve(address(amm), type(uint256).max);
        vm.expectRevert(AMM.AMMSlippage.selector);
        amm.swap(address(token0), 10 ether, type(uint256).max);
        vm.stopPrank();
    }

    function test_RevertSwapZeroIn() public {
        _addBoth(lp1, 100 ether, 400 ether);
        vm.expectRevert(AMM.AMMInsufficientAmount.selector);
        amm.swap(address(token0), 0, 0);
    }

    function test_RevertSwapInvalidToken() public {
        _addBoth(lp1, 100 ether, 400 ether);
        vm.expectRevert(AMM.AMMInvalidToken.selector);
        amm.swap(address(0xdead), 1 ether, 0);
    }

    function test_RevertAddLiquidityZeroAmount() public {
        vm.startPrank(lp1);
        token0.approve(address(amm), type(uint256).max);
        token1.approve(address(amm), type(uint256).max);
        vm.expectRevert(AMM.AMMInsufficientAmount.selector);
        amm.addLiquidity(0, 0, 0, 0);
        vm.stopPrank();
    }

    function test_LargeSwapPriceImpactStillExecutes() public {
        _addBoth(lp1, 100 ether, 400 ether);
        uint256 kBefore = amm.k();
        vm.startPrank(trader);
        IERC20(address(token0)).approve(address(amm), type(uint256).max);
        uint256 out = amm.swap(address(token0), 40 ether, 0);
        vm.stopPrank();
        assertGt(out, 0);
        assertGe(amm.k(), kBefore);
    }

    function testFuzz_SwapIncreasesK(uint256 amountIn) public {
        _addBoth(lp1, 100 ether, 400 ether);
        uint256 rOut = amm.reserve1();
        uint256 rIn = amm.reserve0();
        // Keep swap small enough that pool is not drained (Uniswap-style guard).
        uint256 maxIn = rIn / 5;
        amountIn = bound(amountIn, 1 wei, maxIn);
        uint256 k0 = amm.k();

        vm.startPrank(trader);
        IERC20(address(token0)).approve(address(amm), type(uint256).max);
        uint256 minOut = amm.getAmountOut(amountIn, rIn, rOut) - 1;
        amm.swap(address(token0), amountIn, minOut);
        vm.stopPrank();

        assertGe(amm.k(), k0);
    }

    function test_SwapEmitsEvent() public {
        _addBoth(lp1, 100 ether, 400 ether);
        uint256 expectedOut = amm.getAmountOut(1 ether, amm.reserve0(), amm.reserve1());
        vm.startPrank(trader);
        IERC20(address(token0)).approve(address(amm), type(uint256).max);
        vm.expectEmit(true, true, true, true);
        emit Swap(trader, address(token0), 1 ether, address(token1), expectedOut);
        amm.swap(address(token0), 1 ether, 0);
        vm.stopPrank();
    }
}
