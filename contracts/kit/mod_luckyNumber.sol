// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 幸运数字：买入得到的代币数量尾数能被 N 整除时，这笔税返还给买家
contract LuckyNumberMod is IModule {
    address public token;
    bool public initialized;
    uint256 public n;
    address public pendingWinner;
    uint256 public totalWins;
    uint256 public pot;

    event Refund(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 _n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        n = _n == 0 ? 1000 : _n;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 refund = pot; pot = 0;
            (bool ok,) = w.call{value: refund}("");
            if (!ok) pot = refund;
            totalWins += 1;
            emit Refund(w, refund);
        }
    }

    function onBuy(address buyer, uint256 tokensOut, uint256) external override onlyToken {
        if (tokensOut % n == 0) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
