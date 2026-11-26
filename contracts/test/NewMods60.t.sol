// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {HolderShareMod} from "../kit/mod_holderShare.sol";
import {RefRankMod} from "../kit/mod_refRank.sol";

contract MockTok {
    mapping(address => uint256) public balanceOf;
    function setBal(address who, uint256 v) external { balanceOf[who] = v; }
    function mainPair() external pure returns (address) { return address(0); }
}

/// V2.1 模块升级测试：持仓分红实时化（内盘即领）+ 师徒榜 7 天周期滚动
contract NewMods60Test is Test {
    MockTok tk;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xC0C);
    address dave = address(0xD0D);

    function setUp() public {
        tk = new MockTok();
        vm.deal(address(tk), 10 ether);
    }

    function test_holderShare_live_dividend() public {
        address payable m = payable(address(new ModProxy(address(new HolderShareMod()), address(tk), "")));
        vm.deal(address(this), 10 ether);
        // 初始无人持仓 → 1 ether 挂账
        vm.prank(address(tk)); (bool o1,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether)); require(o1);
        assertEq(HolderShareMod(m).carry(), 1 ether, "carry while no holders");
        // alice 持仓 100 → 承接挂账
        tk.setBal(alice, 100e18);
        vm.prank(address(tk)); (bool o2,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 0, 0)); require(o2);
        assertEq(HolderShareMod(m).carry(), 0, "carry flushed to alice");
        assertEq(HolderShareMod(m).pending(alice), 1 ether, "alice got carry");
        // bob 先持有 300，再进第二笔税 2 ether → bob 对持有期间有份：2 的 300/400 = 1.5
        tk.setBal(bob, 300e18);
        vm.prank(address(tk)); (bool o4,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", bob, 0, 0)); require(o4);
        vm.prank(address(tk)); (bool o3,) = m.call{value: 2 ether}(abi.encodeWithSignature("onTax(uint256)", 2 ether)); require(o3);
        assertEq(HolderShareMod(m).claimable(bob), 1.5 ether, "bob only while holding");
        // alice：挂账 1 + 2 ether 的 100/400 = 0.5 → 共 1.5
        assertEq(HolderShareMod(m).claimable(alice), 1.5 ether, "alice carry + share");
        vm.prank(alice); (bool o5,) = m.call(abi.encodeWithSignature("claim()")); require(o5);
        assertEq(alice.balance, 1.5 ether, "alice claimed");
        vm.prank(bob); (bool o6,) = m.call(abi.encodeWithSignature("claim()")); require(o6);
        assertEq(bob.balance, 1.5 ether, "bob claimed");
    }

    function test_refRank_weekly_rolling() public {
        address payable m = payable(address(new ModProxy(address(new RefRankMod()), address(tk), abi.encode(uint256(7)))));
        vm.deal(address(this), 10 ether);
        // alice 绑 bob 为下线
        vm.prank(alice); (bool o0,) = m.call(abi.encodeWithSignature("bindBatch(address[])", toAddrArr(bob))); require(o0);
        // bob 买 → alice 直推+1
        vm.prank(address(tk)); (bool o1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", bob, 0, 1 ether)); require(o1);
        vm.prank(address(tk)); (bool o2,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether)); require(o2);
        // 一周后 carol 买 → 滚动：alice 拿 40%
        vm.warp(8 days);
        uint256 aBefore = alice.balance;
        vm.prank(address(tk)); (bool o3,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", carol, 0, 1 ether)); require(o3);
        assertEq(alice.balance - aBefore, 0.4 ether, "round 1: alice top 40%");
        assertEq(RefRankMod(m).round(), 1, "round rolled");
        assertEq(RefRankMod(m).invites(alice), 0, "invites reset");
        // 毕业（A2）在周期内不重复结算
        vm.prank(address(tk)); (bool o4,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(o4);
        assertEq(RefRankMod(m).round(), 1, "graduation mid-period no double-settle");
        // 第二周：alice 再推新地址 dave → 第二轮到账
        vm.prank(alice); (bool o5,) = m.call(abi.encodeWithSignature("bindBatch(address[])", toAddrArr(dave))); require(o5);
        vm.prank(address(tk)); (bool o6,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", dave, 0, 1 ether)); require(o6);
        vm.warp(15 days);
        uint256 a2 = alice.balance;
        vm.prank(address(tk)); (bool o7,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", bob, 0, 1 ether)); require(o7);
        assertGt(alice.balance - a2, 0, "round 2 paid again");
        assertEq(RefRankMod(m).round(), 2, "second round");
    }

    function toAddrArr(address a) internal pure returns (address[] memory arr) {
        arr = new address[](1);
        arr[0] = a;
    }
}
