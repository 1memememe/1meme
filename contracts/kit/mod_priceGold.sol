// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 价格黄金带：价格处于发行价 1.1-1.2 倍区间（温和上涨带）→ 返税
contract PriceGoldMod is IModule {
    address public token;
    bool public initialized;
    uint256 public issuePrice;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Gold(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
        (bool ok, bytes memory ret) = t.staticcall(abi.encodeWithSignature("price()"));
        issuePrice = (ok && ret.length >= 32) ? abi.decode(ret, (uint256)) : 0;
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
            emit Gold(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (issuePrice == 0) return;
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        uint256 p = abi.decode(ret, (uint256));
        if (p >= issuePrice * 11 / 10 && p <= issuePrice * 12 / 10) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
