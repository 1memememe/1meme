// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 两队竞赛：地址末位偶数/奇数分两队，毕业时总交易量更大的队获胜，
/// 赢家队的贡献者按贡献量分奖池
contract TeamBattleMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public volume;
    uint256 public evenVolume;
    uint256 public oddVolume;
    uint256 public pot;
    bool public graduated;
    bool public evenWins;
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

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken { _add(buyer, paid); }
    function onSell(address seller, uint256, uint256 received) external override onlyToken { _add(seller, received); }

    function _add(address who, uint256 amt) internal {
        if (amt == 0) return;
        volume[who] += amt;
        if (uint256(uint160(who)) % 2 == 0) evenVolume += amt; else oddVolume += amt;
    }

    function onGraduated(address, uint256) external override onlyToken {
        graduated = true;
        evenWins = evenVolume >= oddVolume;
    }

    function onMyTeam(address who) public view returns (bool) {
        bool even = uint256(uint160(who)) % 2 == 0;
        return even == evenWins;
    }

    function pending(address who) public view returns (uint256) {
        if (!graduated || volume[who] == 0) return 0;
        if (!onMyTeam(who)) return 0;
        uint256 teamVol = evenWins ? evenVolume : oddVolume;
        if (teamVol == 0) return 0;
        uint256 due = pot * volume[who] / teamVol;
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
