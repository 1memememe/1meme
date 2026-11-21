// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 三档回购线：价格跌破发行价 70%/60%/50% 各触发一次，每次发税池 1/3 给买入者
contract PriceThreeTierMod is IModule {
    address public token;
    bool public initialized;
    uint256 public issuePrice;
    uint256 public level;   // 已触发档数 0-3
    uint256 public pot;

    event Tier(uint256 level, address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
        (bool ok, bytes memory ret) = t.staticcall(abi.encodeWithSignature("price()"));
        issuePrice = (ok && ret.length >= 32) ? abi.decode(ret, (uint256)) : 0;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (issuePrice == 0 || level >= 3) return;
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        uint256 p = abi.decode(ret, (uint256));
        for (uint256 lv = level + 1; lv <= 3; lv++) {
            uint256 line = issuePrice * (8 - lv) / 10;   // 70/60/50%
            if (p <= line) {
                level = lv;
                uint256 prize = pot / 3;
                pot -= prize;
                (bool s,) = buyer.call{value: prize}("");
                if (!s) pot += prize;
                emit Tier(lv, buyer, prize);
            }
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
