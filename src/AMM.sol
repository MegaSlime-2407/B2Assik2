// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {LPToken} from "./LPToken.sol";

/// @notice Constant-product AMM (Uniswap V2 style) with 0.3% swap fee.
contract AMM {
    using SafeERC20 for IERC20;

    IERC20 public immutable token0;
    IERC20 public immutable token1;
    LPToken public immutable lpToken;

    uint256 public reserve0;
    uint256 public reserve1;

    uint256 private constant MINIMUM_LIQUIDITY = 10 ** 3;
    /// @dev Fee = 0.3% => amount after fee = amount * 997 / 1000
    uint256 private constant FEE_NUM = 997;
    uint256 private constant FEE_DEN = 1000;

    event LiquidityAdded(address indexed provider, uint256 amount0, uint256 amount1, uint256 liquidityMinted);
    event LiquidityRemoved(address indexed provider, uint256 amount0, uint256 amount1, uint256 liquidityBurned);
    event Swap(
        address indexed trader,
        address indexed tokenIn,
        uint256 amountIn,
        address indexed tokenOut,
        uint256 amountOut
    );

    error AMMInvalidToken();
    error AMMInsufficientAmount();
    error AMMInsufficientLiquidity();
    error AMMSlippage();

    constructor(address _token0, address _token1) {
        require(_token0 != address(0) && _token1 != address(0) && _token0 < _token1, "AMM: tokens");
        token0 = IERC20(_token0);
        token1 = IERC20(_token1);
        lpToken = new LPToken(address(this), "AMM LP", "ALP");
    }

    function _updateReserves(uint256 bal0, uint256 bal1) private {
        reserve0 = bal0;
        reserve1 = bal1;
    }

    /// @notice First deposit sets the price ratio; later deposits are proportional.
    function addLiquidity(uint256 amount0Desired, uint256 amount1Desired, uint256 amount0Min, uint256 amount1Min)
        external
        returns (uint256 liquidity)
    {
        uint256 bal0 = token0.balanceOf(address(this));
        uint256 bal1 = token1.balanceOf(address(this));

        uint256 amount0;
        uint256 amount1;

        if (reserve0 == 0 && reserve1 == 0) {
            amount0 = amount0Desired;
            amount1 = amount1Desired;
        } else {
            uint256 amount1Optimal = _quote(amount0Desired, reserve0, reserve1);
            if (amount1Optimal <= amount1Desired) {
                require(amount1Optimal >= amount1Min, "AMM: slippage 1");
                amount0 = amount0Desired;
                amount1 = amount1Optimal;
            } else {
                uint256 amount0Optimal = _quote(amount1Desired, reserve1, reserve0);
                assert(amount0Optimal <= amount0Desired);
                require(amount0Optimal >= amount0Min, "AMM: slippage 0");
                amount0 = amount0Optimal;
                amount1 = amount1Desired;
            }
        }

        if (amount0 == 0 || amount1 == 0) revert AMMInsufficientAmount();

        token0.safeTransferFrom(msg.sender, address(this), amount0);
        token1.safeTransferFrom(msg.sender, address(this), amount1);

        bal0 = token0.balanceOf(address(this));
        bal1 = token1.balanceOf(address(this));

        uint256 _totalSupply = lpToken.totalSupply();
        if (_totalSupply == 0) {
            liquidity = _sqrt(amount0 * amount1) - MINIMUM_LIQUIDITY;
            require(liquidity > 0, "AMM: liq");
            lpToken.mint(address(1), MINIMUM_LIQUIDITY);
        } else {
            liquidity = _min(amount0 * _totalSupply / reserve0, amount1 * _totalSupply / reserve1);
        }
        require(liquidity > 0, "AMM: liq mint");
        lpToken.mint(msg.sender, liquidity);
        _updateReserves(bal0, bal1);
        emit LiquidityAdded(msg.sender, amount0, amount1, liquidity);
    }

    function removeLiquidity(uint256 liquidity, uint256 amount0Min, uint256 amount1Min)
        external
        returns (uint256 amount0, uint256 amount1)
    {
        uint256 bal0 = token0.balanceOf(address(this));
        uint256 bal1 = token1.balanceOf(address(this));
        uint256 _totalSupply = lpToken.totalSupply();

        amount0 = liquidity * bal0 / _totalSupply;
        amount1 = liquidity * bal1 / _totalSupply;
        require(amount0 >= amount0Min && amount1 >= amount1Min, "AMM: slippage rm");

        IERC20(address(lpToken)).safeTransferFrom(msg.sender, address(this), liquidity);
        lpToken.burnHeld(liquidity);

        token0.safeTransfer(msg.sender, amount0);
        token1.safeTransfer(msg.sender, amount1);

        bal0 = token0.balanceOf(address(this));
        bal1 = token1.balanceOf(address(this));
        _updateReserves(bal0, bal1);
        emit LiquidityRemoved(msg.sender, amount0, amount1, liquidity);
    }

    /// @param tokenIn Must be token0 or token1. `amountOutMin` is slippage protection.
    function swap(address tokenIn, uint256 amountIn, uint256 amountOutMin) external returns (uint256 amountOut) {
        if (tokenIn != address(token0) && tokenIn != address(token1)) revert AMMInvalidToken();
        if (amountIn == 0) revert AMMInsufficientAmount();

        bool zeroForOne = tokenIn == address(token0);
        (uint256 reserveIn, uint256 reserveOut) = zeroForOne ? (reserve0, reserve1) : (reserve1, reserve0);

        amountOut = getAmountOut(amountIn, reserveIn, reserveOut);
        if (amountOut < amountOutMin) revert AMMSlippage();
        if (amountOut >= reserveOut) revert AMMInsufficientLiquidity();

        IERC20(tokenIn).safeTransferFrom(msg.sender, address(this), amountIn);

        IERC20 outTok = zeroForOne ? token1 : token0;
        outTok.safeTransfer(msg.sender, amountOut);

        uint256 bal0 = token0.balanceOf(address(this));
        uint256 bal1 = token1.balanceOf(address(this));
        _updateReserves(bal0, bal1);

        emit Swap(msg.sender, tokenIn, amountIn, address(outTok), amountOut);
    }

    /// @dev Uniswap V2 style: amountIn * 997 * reserveOut / (reserveIn * 1000 + amountIn * 997)
    function getAmountOut(uint256 amountIn, uint256 reserveIn, uint256 reserveOut)
        public
        pure
        returns (uint256 amountOut)
    {
        require(amountIn > 0 && reserveIn > 0 && reserveOut > 0, "AMM: getOut");
        uint256 amountInWithFee = amountIn * FEE_NUM;
        uint256 numerator = amountInWithFee * reserveOut;
        uint256 denominator = reserveIn * FEE_DEN + amountInWithFee;
        amountOut = numerator / denominator;
    }

    function k() external view returns (uint256) {
        return reserve0 * reserve1;
    }

    function _quote(uint256 amountA, uint256 reserveA, uint256 reserveB) private pure returns (uint256 amountB) {
        require(amountA > 0, "AMM: quote");
        amountB = amountA * reserveB / reserveA;
    }

    function _sqrt(uint256 y) private pure returns (uint256 z) {
        if (y > 3) {
            z = y;
            uint256 x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            }
        } else if (y != 0) {
            z = 1;
        }
    }

    function _min(uint256 a, uint256 b) private pure returns (uint256) {
        return a < b ? a : b;
    }
}
