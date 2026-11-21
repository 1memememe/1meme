// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 邀请竞赛：按推荐人聚合被推荐人的交易量，毕业时按量比例分奖池（推荐人领取）
contract InviteContestMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public refVolume;
    uint256 public totalVolume;
    uint256 public pot;
    bool public graduated;
    mapping(address => uint256) public claimed;

    event Claimed(address indexed ref, uint256 amount);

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
        address ref = (ok && ret.length >= 32) ? abi.decode(ret, (address)) : address(0);
        if (ref == address(0) || ref == buyer) return;
        refVolume[ref] += paid;
        totalVolume += paid;
    }

    function onSell(address seller, uint256, uint256 received) external override onlyToken {
        if (received == 0) return;
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("referrer(address)", seller));
        address ref = (ok && ret.length >= 32) ? abi.decode(ret, (address)) : address(0);
        if (ref == address(0) || ref == seller) return;
        refVolume[ref] += received;
        totalVolume += received;
    }

    function onGraduated(address, uint256) external override onlyToken { graduated = true; }

    function pending(address ref) public view returns (uint256) {
        if (!graduated || totalVolume == 0 || refVolume[ref] == 0) return 0;
        uint256 due = pot * refVolume[ref] / totalVolume;
        return due > claimed[ref] ? due - claimed[ref] : 0;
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
