// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ModProxy} from "./ModProxy.sol";

/// V20 工厂：单一内核字节码白名单 + 模块实现注册表 + 按需创建模块代理
/// 300 个模块时组合不再爆炸：代币字节码恒定，模块 = 实现代码（登记）+ 每币代理（隔离状态）
contract LaunchpadV20 {
    address public immutable platform;
    uint256 public creationFee = 0.001 ether;

    mapping(bytes32 => bool) public approved;    // keccak(initCode) → 是否允许部署
    mapping(address => bool) public isImpl;      // 模块实现代码（平台登记）
    mapping(address => bool) public isProxy;     // 工厂创建的模块代理（每个代币一份）
    address[] public tokens;

    event ModuleRegistered(address indexed module, bool allowed);

    event CodeApproved(bytes32 indexed codeHash, bool allowed);
    event TokenCreated(address indexed token, address indexed creator, bytes32 indexed codeHash);

    constructor(address pf) { platform = pf; }

    function setCreationFee(uint256 f) external {
        require(msg.sender == platform, "auth");
        creationFee = f;
    }

    /// 平台登记"这段代码是官方拼装产物"
    function approveCode(bytes32 h, bool allow) external {
        require(msg.sender == platform, "auth");
        approved[h] = allow;
        emit CodeApproved(h, allow);
    }

    function registerImpl(address impl, bool allow) external {
        require(msg.sender == platform, "auth");
        require(impl.code.length > 0, "nocode");
        isImpl[impl] = allow;
        emit ModuleRegistered(impl, allow);
    }

    function registerManyImpls(address[] calldata impls, bool allow) external {
        require(msg.sender == platform, "auth");
        for (uint256 i = 0; i < impls.length; i++) { isImpl[impls[i]] = allow; emit ModuleRegistered(impls[i], allow); }
    }

    /// 代币构造时调用：为这个代币创建一份模块代理（状态与其它代币隔离）
    function createModule(address impl, bytes calldata initData) external returns (address proxy) {
        require(isImpl[impl], "impl not registered");
        proxy = address(new ModProxy(impl, msg.sender, initData));
        isProxy[proxy] = true;
    }

    function approveMany(bytes32[] calldata hs) external {
        require(msg.sender == platform, "auth");
        for (uint256 i = 0; i < hs.length; i++) { approved[hs[i]] = true; emit CodeApproved(hs[i], true); }
    }

    function predict(bytes32 codeHash, bytes32 salt) public view returns (address) {
        return address(uint160(uint256(keccak256(abi.encodePacked(
            bytes1(0xff), address(this), salt, codeHash
        )))));
    }

    /// 部署：code 必须是已登记的组合；args 是构造函数参数（每个币不同，不参与白名单）
    function deploy(bytes memory code, bytes memory args, bytes32 salt) external payable returns (address token) {
        require(msg.value >= creationFee, "fee");
        bytes32 h = keccak256(code);
        require(approved[h], "code not approved");

        bytes memory initCode = abi.encodePacked(code, args);
        assembly {
            token := create2(0, add(initCode, 0x20), mload(initCode), salt)
        }
        require(token != address(0), "deploy failed");
        tokens.push(token);

        (bool ok,) = platform.call{value: creationFee}("");
        require(ok, "fee transfer");
        uint256 refund = msg.value - creationFee;
        if (refund > 0) { (bool r,) = msg.sender.call{value: refund}(""); require(r, "refund"); }

        emit TokenCreated(token, msg.sender, h);
    }

    /// 地址预测：codeHash + salt（与参数无关）
    function predictWith(bytes32 codeHash, bytes32 salt) external view returns (address) {
        // 注意：真实地址还依赖 args，这里仅供"代码相同"时使用
        return address(uint160(uint256(keccak256(abi.encodePacked(bytes1(0xff), address(this), salt, codeHash)))));
    }

    function tokenCount() external view returns (uint256) { return tokens.length; }

    function list(uint256 from, uint256 n) external view returns (address[] memory out) {
        uint256 len = tokens.length;
        if (from >= len) return new address[](0);
        uint256 end = from + n > len ? len : from + n;
        out = new address[](end - from);
        for (uint256 i = from; i < end; i++) out[i - from] = tokens[i];
    }

    receive() external payable {}
}
