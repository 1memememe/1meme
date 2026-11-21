// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 二级推荐：一级推荐人分 70%、二级推荐人分 30% 的毕业奖池（按各自带来的量）
contract ReferralTreeMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public l1Vol;   // 一级推荐人累计量
    mapping(address => uint256) public l2Vol;   // 二级推荐人累计量
    uint256 public totalL1;
    uint256 public totalL2;
    uint256 public pot;
    bool public graduated;
    mapping(address => uint256) public claimed;

    event Claimed(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid == 0) return;
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("referrer(address)", buyer));
        address r1 = (ok && ret.length >= 32) ? abi.decode(ret, (address)) : address(0);
        if (r1 != address(0) && r1 != buyer) {
            l1Vol[r1] += paid;
            totalL1 += paid;
            (bool ok2, bytes memory ret2) = token.staticcall(abi.encodeWithSignature("referrer(address)", r1));
            address r2 = (ok2 && ret2.length >= 32) ? abi.decode(ret2, (address)) : address(0);
            if (r2 != address(0) && r2 != r1) {
                l2Vol[r2] += paid;
                totalL2 += paid;
            }
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken { graduated = true; }

    function pending(address who) public view returns (uint256) {
        if (!graduated) return 0;
        uint256 due = 0;
        if (totalL1 > 0 && l1Vol[who] > 0) due += pot * 7 / 10 * l1Vol[who] / totalL1;
        if (totalL2 > 0 && l2Vol[who] > 0) due += pot * 3 / 10 * l2Vol[who] / totalL2;
        return due > claimed[who] ? due - claimed[who] : 0;
    }

    function claim() external {
        uint256 amt = pending(msg.sender);
        require(amt > 0, "none");
        claimed[msg.sender] += amt;
        (bool ok,) = msg.sender.call{value: amt}("");
        require(ok, "pay");
        emit Claimed(msg.sender, amt);
    }

    receive() external payable {}
}
