// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 整数价格彩蛋：当前价格（wei）是 1000 的倍数 → 返税
contract PriceRoundMod is IModule {
    address public token;
    bool public initialized;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Round(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot; pot = 0;
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalHits += 1;
            emit Round(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        if (abi.decode(ret, (uint256)) % 1000 == 0) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
