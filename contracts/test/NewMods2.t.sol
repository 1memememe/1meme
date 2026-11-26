// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {InviteContestMod} from "../kit/mod_inviteContest.sol";
import {SeasonPointsMod} from "../kit/mod_seasonPoints.sol";
import {DipBuyMod} from "../kit/mod_dipBuy.sol";
import {PeakSignalMod} from "../kit/mod_peakSignal.sol";
import {HolderShareMod} from "../kit/mod_holderShare.sol";
import {TeamBattleMod} from "../kit/mod_teamBattle.sol";

contract MockPriceToken {
    uint256 public price_;
    mapping(address => address) public referrer;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
    function setRef(address who, address ref) external { referrer[who] = ref; }
}

contract NewMods2Test is Test {
    MockPriceToken tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        tk = new MockPriceToken(6250000000);
        token = address(tk);
        vm.deal(token, 10 ether);
        vm.deal(address(this), 10 ether);
    }

    function proxy(address impl, bytes memory data) internal returns (address) {
        return address(new ModProxy(impl, token, data));
    }

    function test_inviteContest() public {
        address m = proxy(address(new InviteContestMod()), "");
        tk.setRef(alice, bob);          // alice 的推荐人是 bob
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0.2 ether)); require(ok1);
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.2 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.2 ether))); require(ok2);
        vm.prank(token);
        (bool ok3,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok3);
        uint256 before = bob.balance;
        vm.prank(bob);
        (bool ok4,) = m.call(abi.encodeWithSignature("claim()")); require(ok4);
        assertEq(bob.balance - before, 0.2 ether, "ref gets pot");
    }

    function test_seasonPoints() public {
        address m = proxy(address(new SeasonPointsMod()), "");
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0.1 ether)); require(ok1);
        vm.prank(token);
        (bool ok2,) = m.call(abi.encodeWithSignature("onSell(address,uint256,uint256)", bob, 50, 0.3 ether)); require(ok2);
        vm.prank(token);
        (bool ok3,) = m.call{value: 0.4 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.4 ether))); require(ok3);
        vm.prank(token);
        (bool ok4,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok4);
        uint256 before = bob.balance;
        vm.prank(bob);
        (bool ok5,) = m.call(abi.encodeWithSignature("claim()")); require(ok5);
        assertEq(bob.balance - before, 0.3 ether, "bob 3/4");
    }

    function test_dipBuyTriggers() public {
        address m = proxy(address(new DipBuyMod()), abi.encode(uint256(2000))); // 跌 20%
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0)); require(ok1); // peak=6.25e9
        tk.setPrice(5000000000);      // 跌 20%
        vm.prank(token);
        (bool ok2,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", bob, 100, 0)); require(ok2);
        uint256 before = bob.balance;
        vm.prank(token);
        (bool ok3,) = m.call{value: 0.2 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.2 ether))); require(ok3);
        assertEq(bob.balance - before, 0.2 ether, "dip refund to bob");
    }

    function test_peakSignal() public {
        address m = proxy(address(new PeakSignalMod()), abi.encode(uint256(3)));
        for (uint256 i = 0; i < 2; i++) {
            tk.setPrice(6250000000 + (i + 1) * 1000);
            vm.prank(token);
            (bool okA,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0)); require(okA);
        }
        tk.setPrice(6250000000 + 3 * 1000);   // 第 3 次新高 → 触发
        vm.prank(token);
        (bool okB,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", bob, 100, 0)); require(okB);
        uint256 before = bob.balance;
        vm.prank(token);
        (bool okC,) = m.call{value: 0.2 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.2 ether))); require(okC);
        assertEq(bob.balance - before, 0.2 ether, "peak prize to bob");
    }

    function test_holderShareGraduation() public {
        // V2.1 实时分红版：内盘即可领，按持仓比例实时结算
        address m = proxy(address(new HolderShareMod()), "");
        vm.mockCall(token, abi.encodeWithSignature("mainPair()"), abi.encode(address(0)));
        vm.mockCall(token, abi.encodeWithSignature("balanceOf(address)", alice), abi.encode(uint256(100e18)));
        vm.mockCall(token, abi.encodeWithSignature("balanceOf(address)", bob), abi.encode(uint256(300e18)));
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100e18, 0)); require(ok1);
        vm.prank(token);
        (bool ok2,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", bob, 300e18, 0)); require(ok2);
        vm.prank(token);
        (bool ok3,) = m.call{value: 0.4 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.4 ether))); require(ok3);
        uint256 before = alice.balance;
        vm.prank(alice);
        (bool ok5,) = m.call(abi.encodeWithSignature("claim()")); require(ok5);
        assertEq(alice.balance - before, 0.1 ether, "alice 1/4 live");
    }

    function test_teamBattle() public {
        address m = proxy(address(new TeamBattleMod()), "");
        // alice 末位 cE 偶数？0xA11CE 末位 E=14 偶数；bob 0xB0B 末位 B=11 奇数
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0.3 ether)); require(ok1);
        vm.prank(token);
        (bool ok2,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", bob, 100, 0.1 ether)); require(ok2);
        vm.prank(token);
        (bool ok3,) = m.call{value: 0.4 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.4 ether))); require(ok3);
        vm.prank(token);
        (bool ok4,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok4);
        // 偶数队赢 → alice 分全部
        uint256 before = alice.balance;
        vm.prank(alice);
        (bool ok5,) = m.call(abi.encodeWithSignature("claim()")); require(ok5);
        assertEq(alice.balance - before, 0.4 ether, "even team wins all");
    }
}
