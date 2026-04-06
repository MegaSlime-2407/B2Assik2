// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {TokenA} from "../src/TokenA.sol";
import {TokenB} from "../src/TokenB.sol";
import {LendingPool} from "../src/LendingPool.sol";

contract LendingPoolTest is Test {
    TokenA internal collateral;
    TokenB internal borrowAsset;
    LendingPool internal pool;

    address internal alice = address(0xA11CE);
    address internal bob = address(0xB0B);
    address internal liq = address(0x1001);

    function setUp() public {
        collateral = new TokenA();
        borrowAsset = new TokenB();
        /// @dev ~10% APR components (WAD); liquidation test uses a higher-APR pool.
        pool = new LendingPool(collateral, borrowAsset, 1e17, 1e17);

        collateral.mint(alice, 1_000 ether);
        borrowAsset.mint(alice, 10_000 ether);
        collateral.mint(bob, 1_000 ether);
        borrowAsset.mint(bob, 1_000_000 ether);
        borrowAsset.mint(liq, 1_000_000 ether);
        vm.startPrank(liq);
        borrowAsset.transfer(address(pool), 500_000 ether);
        vm.stopPrank();
    }

    function test_DepositIncreasesCollateral() public {
        vm.startPrank(alice);
        collateral.approve(address(pool), type(uint256).max);
        pool.deposit(100 ether);
        vm.stopPrank();
        assertEq(pool.collateralDeposited(alice), 100 ether);
    }

    function test_WithdrawWithNoDebt() public {
        vm.startPrank(alice);
        collateral.approve(address(pool), type(uint256).max);
        pool.deposit(100 ether);
        pool.withdraw(40 ether);
        vm.stopPrank();
        assertEq(pool.collateralDeposited(alice), 60 ether);
    }

    function test_BorrowWithinLTV() public {
        vm.startPrank(alice);
        collateral.approve(address(pool), type(uint256).max);
        pool.deposit(100 ether);
        pool.borrow(75 ether);
        vm.stopPrank();
        assertEq(pool.debtOf(alice), 75 ether);
    }

    function test_RevertBorrowExceedsLTV() public {
        vm.startPrank(alice);
        collateral.approve(address(pool), type(uint256).max);
        pool.deposit(100 ether);
        vm.expectRevert(bytes("LendingPool: LTV"));
        pool.borrow(76 ether);
        vm.stopPrank();
    }

    function test_RevertBorrowWithZeroCollateral() public {
        vm.startPrank(alice);
        vm.expectRevert(bytes("LendingPool: LTV"));
        pool.borrow(1 ether);
        vm.stopPrank();
    }

    function test_RepayPartial() public {
        vm.startPrank(alice);
        collateral.approve(address(pool), type(uint256).max);
        pool.deposit(100 ether);
        pool.borrow(60 ether);
        borrowAsset.approve(address(pool), type(uint256).max);
        pool.repay(20 ether);
        vm.stopPrank();
        assertEq(pool.debtOf(alice), 40 ether);
    }

    function test_RepayFull() public {
        vm.startPrank(alice);
        collateral.approve(address(pool), type(uint256).max);
        pool.deposit(100 ether);
        pool.borrow(50 ether);
        uint256 d = pool.debtOf(alice);
        borrowAsset.approve(address(pool), type(uint256).max);
        pool.repay(d);
        vm.stopPrank();
        assertEq(pool.debtOf(alice), 0);
    }

    function test_RevertWithdrawWithOutstandingDebtBreaksHF() public {
        vm.startPrank(alice);
        collateral.approve(address(pool), type(uint256).max);
        pool.deposit(100 ether);
        pool.borrow(70 ether);
        vm.expectRevert(bytes("LendingPool: hf"));
        pool.withdraw(50 ether);
        vm.stopPrank();
    }

    function test_LiquidationAfterAccruedInterest() public {
        LendingPool p = new LendingPool(collateral, borrowAsset, 35e16, 0);
        vm.prank(liq);
        borrowAsset.transfer(address(p), 500_000 ether);

        vm.startPrank(alice);
        collateral.approve(address(p), type(uint256).max);
        p.deposit(100 ether);
        p.borrow(74 ether);
        vm.stopPrank();

        vm.warp(block.timestamp + 200 days);

        vm.startPrank(bob);
        collateral.approve(address(p), type(uint256).max);
        p.deposit(1 wei);
        vm.stopPrank();
        assertLe(p.healthFactor(alice), 1e18);

        vm.startPrank(bob);
        borrowAsset.approve(address(p), type(uint256).max);
        uint256 repay = p.debtOf(alice);
        p.liquidate(alice, repay, 0);
        vm.stopPrank();

        assertEq(p.debtOf(alice), 0);
    }

    function test_InterestAccrualOverTime() public {
        vm.startPrank(alice);
        collateral.approve(address(pool), type(uint256).max);
        pool.deposit(200 ether);
        pool.borrow(100 ether);
        vm.stopPrank();

        uint256 d0 = pool.debtOf(alice);
        vm.warp(block.timestamp + 30 days);

        vm.startPrank(bob);
        collateral.approve(address(pool), type(uint256).max);
        pool.deposit(1 wei);
        vm.stopPrank();

        assertGt(pool.debtOf(alice), d0);
    }

    function test_RevertLiquidateHealthyPosition() public {
        vm.startPrank(alice);
        collateral.approve(address(pool), type(uint256).max);
        pool.deposit(100 ether);
        pool.borrow(50 ether);
        vm.stopPrank();

        vm.startPrank(bob);
        borrowAsset.approve(address(pool), type(uint256).max);
        vm.expectRevert(bytes("LendingPool: healthy"));
        pool.liquidate(alice, 1 ether, 0);
        vm.stopPrank();
    }

    function test_RevertDepositZero() public {
        vm.expectRevert(LendingPool.LendingPoolInvalidAmount.selector);
        pool.deposit(0);
    }

    function test_UtilizationIncreasesBorrowApr() public {
        uint256 apr0 = pool.borrowAprWad();
        vm.startPrank(alice);
        collateral.approve(address(pool), type(uint256).max);
        pool.deposit(1000 ether);
        pool.borrow(700 ether);
        vm.stopPrank();
        assertGt(pool.utilization(), 0);
        assertGt(pool.borrowAprWad(), apr0);
    }
}
