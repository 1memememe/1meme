// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 五档阶梯：价格每突破发行价的 120%/140%/160%/180%/200% 各触发一次，
/// 每次把当前税池的 20% 发给突破那笔的买家
contract PriceLadder5Mod is IModule {
    address public token;
    bool public initialized;
    uint256 public issuePrice;
    uint256 public level;        // 已触发的最高档（0-5）
    uint256 public pot;
    uint256 public totalHits;

    event Ladder(uint256 level, address indexed who, uint256 amount);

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
        if (issuePrice == 0) return;
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        uint256 p = abi.decode(ret, (uint256));
        for (uint256 lv = level + 1; lv <= 5; lv++) {
            if (p >= issuePrice + (issuePrice * lv * 20) / 100) {
                level = lv;
                uint256 prize = pot / 5;
                pot -= prize;
                (bool s,) = buyer.call{value: prize}("");
                if (!s) pot += prize;
                totalHits += 1;
                emit Ladder(lv, buyer, prize);
            }
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
