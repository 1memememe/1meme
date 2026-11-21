// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 金叉彩蛋：价格首次突破发行价 + X% 时，税池发给突破那笔的买家
contract GoldenCrossMod is IModule {
    address public token;
    bool public initialized;
    uint256 public pctBps;
    uint256 public issuePrice;
    bool public crossed;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Cross(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 pct = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        pctBps = pct == 0 ? 5000 : pct;   // 默认 +50%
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
            emit Cross(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (crossed) return;
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        uint256 p = abi.decode(ret, (uint256));
        if (p >= issuePrice + (issuePrice * pctBps) / 10000) { crossed = true; pendingWinner = buyer; }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
