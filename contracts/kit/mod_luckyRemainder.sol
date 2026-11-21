// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 幸运余数：买入金额除以发行价的余数等于设定值 N → 返税
contract LuckyRemainderMod is IModule {
    address public token;
    bool public initialized;
    uint256 public issuePrice;
    uint256 public target;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Remainder(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        (bool ok, bytes memory ret) = t.staticcall(abi.encodeWithSignature("price()"));
        issuePrice = (ok && ret.length >= 32) ? abi.decode(ret, (uint256)) : 1;
        if (issuePrice == 0) issuePrice = 1;
        target = (n == 0 || n >= issuePrice) ? issuePrice / 2 : n;   // 钳位，防 0 必中/永不中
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
            emit Remainder(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid % issuePrice == target) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
