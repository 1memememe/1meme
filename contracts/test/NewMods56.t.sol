// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {MilestoneMod} from "../kit/mod_milestone.sol";
import {BotShieldMod} from "../kit/mod_botShield.sol";

contract FakeToken { uint256 public realQuote; function set(uint256 v) external { realQuote = v; } }

contract NewMods56Test is Test {
    function test_milestone_reads_chain() public {
        FakeToken tk = new FakeToken();
        MilestoneMod impl = new MilestoneMod();
        address m = address(new ModProxy(address(impl), address(tk), abi.encode(uint256(1 ether))));
        tk.set(2.5 ether);
        MilestoneMod(m).mark();      // 每次调用 +1 档（前端轮询）
        MilestoneMod(m).mark();
        assertEq(MilestoneMod(m).hits(), 2, "hits from chain");
        tk.set(100 ether);
        MilestoneMod(m).mark();
        MilestoneMod(m).mark();
        assertEq(MilestoneMod(m).hits(), 4, "no fake raised");
    }

    function test_botshield_rehab() public {
        address token = address(0x700E1);
        address a = address(0xA11CE);
        address payable m = payable(address(new ModProxy(address(new BotShieldMod()), token, abi.encode(uint256(3)))));
        vm.startPrank(token);
        (bool o1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", a, 100, 0)); require(o1);
        (bool o2,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", a, 100, 0)); require(o2);   // 3 秒内 → 标 bot
        assertTrue(BotShieldMod(m).isBot(a), "bot flagged");
        vm.warp(10);
        (bool o3,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", a, 100, 0)); require(o3);   // 慢买一次 → 康复
        assertTrue(!BotShieldMod(m).isBot(a), "rehabilitated");
        vm.stopPrank();
    }
}
