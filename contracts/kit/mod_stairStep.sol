// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 阶梯奖励：募资跨过 0.1 BNB 小奖（10% 池）、1 BNB 中奖（50% 池）、10 BNB 大奖（全池）
contract StairStepMod is IModule {
    address public token;
    bool public initialized;
    uint256 public smallAt;
    uint256 public midAt;
    uint256 public bigAt;
    uint256 public smallDone;
    uint256 public midDone;
    uint256 public bigDone;
    uint256 public pot;

    event Step(uint256 level, address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
        smallAt = 0.1 ether;
        midAt = 1 ether;
        bigAt = 10 ether;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("realQuote()"));
        if (!ok || ret.length < 32) return;
        uint256 raised = abi.decode(ret, (uint256));
        uint256 prize = 0;
        uint256 level = 0;
        if (raised >= bigAt && bigDone == 0) { bigDone = 1; prize = pot; level = 3; }
        else if (raised >= midAt && midDone == 0) { midDone = 1; prize = pot / 2; level = 2; }
        else if (raised >= smallAt && smallDone == 0) { smallDone = 1; prize = pot / 10; level = 1; }
        if (prize > 0) {
            pot -= prize;
            (bool s,) = buyer.call{value: prize}("");
            if (!s) pot += prize;
            emit Step(level, buyer, prize);
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
