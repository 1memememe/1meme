// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 自动售货机：买入金额命中价目单（最多 3 个价格点）→ 返税
contract VendingMachineMod is IModule {
    address public token;
    bool public initialized;
    uint256[3] public prices;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Vend(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        token = t;
        if (data.length >= 96) {
            (uint256 a, uint256 b, uint256 c) = abi.decode(data, (uint256, uint256, uint256));
            prices = [a, b, c];
        } else if (data.length >= 32) {
            uint256 a = abi.decode(data, (uint256));
            prices = [a, 0, 0];
        } else {
            prices = [0.01 ether, 0.05 ether, 0.1 ether];
        }
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot * 30 / 100; pot -= prize;   // 审计：单次最多拿池子 30%，池子不被一次性掏空
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalHits += 1;
            emit Vend(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid == 0) return;
        if (paid == prices[0] || paid == prices[1] || paid == prices[2]) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
