// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 价格七：当前价格（wei）末两位是 7 的倍数 → 返税
contract PriceSevenMod is IModule {
    address public token;
    bool public initialized;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Seven(address indexed who, uint256 amount);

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
            emit Seven(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        uint256 tail = abi.decode(ret, (uint256)) % 100;
        if (tail != 0 && tail % 7 == 0) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
