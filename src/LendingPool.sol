// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

/// @notice Simplified lending: deposit `collateralToken`, borrow `borrowToken` at 1:1 price with linear interest.
contract LendingPool {
    using SafeERC20 for IERC20;

    IERC20 public immutable collateralToken;
    IERC20 public immutable borrowToken;

    uint256 public constant MAX_LTV_BPS = 7500;
    uint256 public constant LIQUIDATION_THRESHOLD_BPS = 8000;
    uint256 public constant BPS = 10000;
    uint256 public constant LIQUIDATION_BONUS_BPS = 500;

    /// @dev Annual borrow rate at zero utilization, WAD (1e18 = 100% / year).
    uint256 public immutable baseAprWad;
    /// @dev Added to base APR proportional to utilization (also WAD).
    uint256 public immutable slopeAprWad;

    uint256 public totalBorrowed;
    uint256 public accrualIndex = 1e18;
    uint256 public lastAccrual;

    mapping(address => uint256) public collateralDeposited;
    mapping(address => uint256) public normalizedDebt;

    event Deposited(address indexed user, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);
    event Borrowed(address indexed user, uint256 amount);
    event Repaid(address indexed user, uint256 amount);
    event Liquidated(address indexed user, address indexed liquidator, uint256 debtRepaid, uint256 collateralSeized);

    error LendingPoolInvalidAmount();

    constructor(IERC20 collateral_, IERC20 borrow_, uint256 baseAprWad_, uint256 slopeAprWad_) {
        collateralToken = collateral_;
        borrowToken = borrow_;
        baseAprWad = baseAprWad_;
        slopeAprWad = slopeAprWad_;
        lastAccrual = block.timestamp;
    }

    function utilization() public view returns (uint256) {
        uint256 cash = borrowToken.balanceOf(address(this));
        uint256 total = totalBorrowed + cash;
        if (total == 0) return 0;
        return Math.mulDiv(totalBorrowed, 1e18, total);
    }

    /// @notice Instantaneous borrow APR from the linear model: base + slope * utilization.
    function borrowAprWad() public view returns (uint256) {
        return baseAprWad + Math.mulDiv(slopeAprWad, utilization(), 1e18);
    }

    function _accrue() internal {
        uint256 dt = block.timestamp - lastAccrual;
        lastAccrual = block.timestamp;
        if (dt == 0 || totalBorrowed == 0) return;
        uint256 apr = borrowAprWad();
        uint256 interest = Math.mulDiv(Math.mulDiv(totalBorrowed, apr, 1e18), dt, 365 days);
        uint256 growthFactor = Math.mulDiv(totalBorrowed + interest, 1e18, totalBorrowed);
        accrualIndex = Math.mulDiv(accrualIndex, growthFactor, 1e18);
        totalBorrowed += interest;
    }

    /// @notice Debt in borrow-token units (1:1 vs collateral for this coursework pool).
    function debtOf(address user) public view returns (uint256) {
        return Math.mulDiv(normalizedDebt[user], accrualIndex, 1e18);
    }

    /// @dev HF in WAD: above 1e18 means not liquidatable (debt below 80% of collateral, 1:1 price).
    function healthFactor(address user) public view returns (uint256) {
        uint256 c = collateralDeposited[user];
        uint256 d = debtOf(user);
        if (d == 0) return type(uint256).max;
        return Math.mulDiv(c, LIQUIDATION_THRESHOLD_BPS * 1e18, d * BPS);
    }

    function maxBorrow(address user) public view returns (uint256) {
        return Math.mulDiv(collateralDeposited[user], MAX_LTV_BPS, BPS);
    }

    function deposit(uint256 amount) external {
        if (amount == 0) revert LendingPoolInvalidAmount();
        _accrue();
        collateralToken.safeTransferFrom(msg.sender, address(this), amount);
        collateralDeposited[msg.sender] += amount;
        emit Deposited(msg.sender, amount);
    }

    function borrow(uint256 amount) external {
        if (amount == 0) revert LendingPoolInvalidAmount();
        _accrue();
        uint256 d = debtOf(msg.sender);
        if (d + amount > maxBorrow(msg.sender)) revert("LendingPool: LTV");
        uint256 avail = borrowToken.balanceOf(address(this));
        if (avail < amount) revert("LendingPool: liquidity");
        normalizedDebt[msg.sender] += Math.mulDiv(amount, 1e18, accrualIndex);
        totalBorrowed += amount;
        borrowToken.safeTransfer(msg.sender, amount);
        emit Borrowed(msg.sender, amount);
    }

    function repay(uint256 amount) external {
        if (amount == 0) revert LendingPoolInvalidAmount();
        _accrue();
        uint256 d = debtOf(msg.sender);
        if (amount > d) revert("LendingPool: repay");
        borrowToken.safeTransferFrom(msg.sender, address(this), amount);
        normalizedDebt[msg.sender] -= Math.mulDiv(amount, 1e18, accrualIndex);
        totalBorrowed -= amount;
        emit Repaid(msg.sender, amount);
    }

    function withdraw(uint256 amount) external {
        if (amount == 0) revert LendingPoolInvalidAmount();
        _accrue();
        if (amount > collateralDeposited[msg.sender]) revert("LendingPool: collateral");
        collateralDeposited[msg.sender] -= amount;
        if (healthFactor(msg.sender) <= 1e18) {
            collateralDeposited[msg.sender] += amount;
            revert("LendingPool: hf");
        }
        collateralToken.safeTransfer(msg.sender, amount);
        emit Withdrawn(msg.sender, amount);
    }

    function liquidate(address user, uint256 repayAmount, uint256 minCollateralOut) external {
        if (repayAmount == 0) revert LendingPoolInvalidAmount();
        _accrue();
        if (healthFactor(user) > 1e18) revert("LendingPool: healthy");
        uint256 d = debtOf(user);
        uint256 repayAmt = repayAmount > d ? d : repayAmount;
        uint256 collateralOut = Math.mulDiv(repayAmt, BPS + LIQUIDATION_BONUS_BPS, BPS);
        if (collateralOut < minCollateralOut) revert("LendingPool: minOut");
        if (collateralOut > collateralDeposited[user]) revert("LendingPool: collateral");

        borrowToken.safeTransferFrom(msg.sender, address(this), repayAmt);
        normalizedDebt[user] -= Math.mulDiv(repayAmt, 1e18, accrualIndex);
        totalBorrowed -= repayAmt;
        collateralDeposited[user] -= collateralOut;
        collateralToken.safeTransfer(msg.sender, collateralOut);

        emit Liquidated(user, msg.sender, repayAmt, collateralOut);
    }
}
