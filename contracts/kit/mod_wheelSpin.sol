// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 加权轮盘：买入次数=彩票数，毕业时按权重抽一名买家拿走税池
contract WheelSpinMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public tickets;
    address[] public players;
    mapping(address => bool) public joined;
    uint256 public totalTickets;
    uint256 public pot;
    address public winner;
    uint256 public prize;

    event Spin(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (!joined[buyer] && players.length < 800) { joined[buyer] = true; players.push(buyer); }
        tickets[buyer] += 1;
        totalTickets += 1;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {
        if (totalTickets == 0) return;
        uint256 idx = uint256(keccak256(abi.encodePacked(block.prevrandao, block.number, totalTickets))) % totalTickets;
        address w = _pick(idx);
        if (w == address(0)) return;
        winner = w;
        prize = pot; pot = 0;
        (bool ok,) = w.call{value: prize}("");
        if (!ok) pot = prize;
        emit Spin(w, prize);
    }

    function _pick(uint256 idx) internal view returns (address) {
        uint256 acc = 0;
        for (uint256 i = 0; i < players.length; i++) {
            acc += tickets[players[i]];
            if (acc > idx) return players[i];
        }
        return players[0];
    }

    receive() external payable {}
}
