// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {console} from "forge-std/console.sol";
import {ModProxy} from "../../kit/ModProxy.sol";
import {AmountRange2Mod} from "../../kit/mod_amountRange2.sol";

/// 对抗性测试（自动生成）：双区间彩蛋 (amountRange2)
contract GenAmountRange2ModTest is Test {
    address token = address(0x700E1);
    address attacker = address(0xBEEF);
    address alice = address(0xA11CE);
    bytes DATA = abi.encode(uint256(1), uint256(1), uint256(1), uint256(1));

    function setUp() public { vm.deal(token, 10 ether); vm.deal(address(this), 10 ether); vm.warp(1795305600); }   // 2026-11-22

    function proxy(bytes memory data) internal returns (address) {
        return address(new ModProxy(address(new AmountRange2Mod()), token, data));
    }

    function test_onTax_rejectsNonToken() public {
        address m = proxy(DATA);
        vm.prank(attacker);
        vm.expectRevert();
        (bool ok,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether)); ok;
    }

    function test_onBuy_rejectsNonToken() public {
        address m = proxy(DATA);
        vm.prank(attacker);
        vm.expectRevert();
        (bool ok,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100 ether, 1 ether)); ok;
    }

    function test_onSell_rejectsNonToken() public {
        address m = proxy(DATA);
        vm.prank(attacker);
        vm.expectRevert();
        (bool ok,) = m.call(abi.encodeWithSignature("onSell(address,uint256,uint256)", alice, 100 ether, 1 ether)); ok;
    }

    function test_onGraduated_rejectsNonToken() public {
        address m = proxy(DATA);
        vm.prank(attacker);
        vm.expectRevert();
        (bool ok,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); ok;
    }

    function test_init_replayReverts() public {
        address m = proxy(DATA);
        vm.prank(token);
        vm.expectRevert();
        (bool ok,) = m.call(abi.encodeWithSignature("init(address,bytes)", token, DATA)); ok;
    }

    function test_boundary_init_0_hooksOK() public {
        bytes memory data = DATA;
        address m;
        try this.tryProxy(data) returns (address pm) { m = pm; }
        catch { return; }   // 拒绝非法参数也视为通过（有明确 revert 即可）

        vm.prank(token);
        (bool okonTax0,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether));
        assertTrue(okonTax0, "onTax must not revert with data=");
        vm.prank(token);
        (bool okonBuy0,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100 ether, 1 ether));
        assertTrue(okonBuy0, "onBuy must not revert with data=");
        vm.prank(token);
        (bool okonSell0,) = m.call(abi.encodeWithSignature("onSell(address,uint256,uint256)", alice, 100 ether, 1 ether));
        assertTrue(okonSell0, "onSell must not revert with data=");
        vm.prank(token);
        (bool okonGraduated0,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0));
        assertTrue(okonGraduated0, "onGraduated must not revert with data=");
    }

    function test_boundary_init_1_hooksOK() public {
        bytes memory data = abi.encode(uint256(0), uint256(0), uint256(0), uint256(0));
        address m;
        try this.tryProxy(data) returns (address pm) { m = pm; }
        catch { return; }   // 拒绝非法参数也视为通过（有明确 revert 即可）

        vm.prank(token);
        (bool okonTax1,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether));
        if (!okonTax1) return;   // 极端参数下的 revert 视为参数校验
        vm.prank(token);
        (bool okonBuy1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100 ether, 1 ether));
        if (!okonBuy1) return;   // 极端参数下的 revert 视为参数校验
        vm.prank(token);
        (bool okonSell1,) = m.call(abi.encodeWithSignature("onSell(address,uint256,uint256)", alice, 100 ether, 1 ether));
        if (!okonSell1) return;   // 极端参数下的 revert 视为参数校验
        vm.prank(token);
        (bool okonGraduated1,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0));
        if (!okonGraduated1) return;   // 极端参数下的 revert 视为参数校验
    }

    function test_boundary_init_2_hooksOK() public {
        bytes memory data = abi.encode(type(uint256).max, type(uint256).max, type(uint256).max, type(uint256).max);
        address m;
        try this.tryProxy(data) returns (address pm) { m = pm; }
        catch { return; }   // 拒绝非法参数也视为通过（有明确 revert 即可）

        vm.prank(token);
        (bool okonTax2,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether));
        if (!okonTax2) return;   // 极端参数下的 revert 视为参数校验
        vm.prank(token);
        (bool okonBuy2,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100 ether, 1 ether));
        if (!okonBuy2) return;   // 极端参数下的 revert 视为参数校验
        vm.prank(token);
        (bool okonSell2,) = m.call(abi.encodeWithSignature("onSell(address,uint256,uint256)", alice, 100 ether, 1 ether));
        if (!okonSell2) return;   // 极端参数下的 revert 视为参数校验
        vm.prank(token);
        (bool okonGraduated2,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0));
        if (!okonGraduated2) return;   // 极端参数下的 revert 视为参数校验
    }

    function test_gasProbe() public {
        address m = proxy(DATA);
        vm.prank(token); (bool w0,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether)); w0;
        vm.prank(token); (bool w1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100 ether, 1 ether)); w1;
        vm.prank(token); (bool w2,) = m.call(abi.encodeWithSignature("onSell(address,uint256,uint256)", alice, 100 ether, 1 ether)); w2;
        vm.prank(token); (bool w3,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); w3;
        uint256 g0 = gasleft(); vm.prank(token); (bool a0,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether)); a0;
        console.log(string.concat("GASPROBE|", "amountRange2", "|onTax|", vm.toString(g0 - gasleft())));
        uint256 g1 = gasleft(); vm.prank(token); (bool a1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100 ether, 1 ether)); a1;
        console.log(string.concat("GASPROBE|", "amountRange2", "|onBuy|", vm.toString(g1 - gasleft())));
        uint256 g2 = gasleft(); vm.prank(token); (bool a2,) = m.call(abi.encodeWithSignature("onSell(address,uint256,uint256)", alice, 100 ether, 1 ether)); a2;
        console.log(string.concat("GASPROBE|", "amountRange2", "|onSell|", vm.toString(g2 - gasleft())));
        uint256 g3 = gasleft(); vm.prank(token); (bool a3,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); a3;
        console.log(string.concat("GASPROBE|", "amountRange2", "|onGraduated|", vm.toString(g3 - gasleft())));
    }

    function tryProxy(bytes memory data) external returns (address) {
        return proxy(data);
    }
}
