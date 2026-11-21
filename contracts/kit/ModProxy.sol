// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// 模块代理：每个代币一份（独立存储），逻辑代码共享（delegatecall 到 impl）
/// impl 的存储变量全部按代币隔离 —— 解决"注册表模式"下模块状态跨币污染问题
contract ModProxy {
    address public immutable impl;
    address public immutable token;

    constructor(address _impl, address _token, bytes memory initData) {
        impl = _impl;
        token = _token;
        // 初始化 impl 的存储变量（init 只能调用一次，由 impl 自己防重入）
        (bool ok, bytes memory ret) = _impl.delegatecall(
            abi.encodeWithSignature("init(address,bytes)", _token, initData)
        );
        if (!ok) { if (ret.length > 0) assembly { revert(add(32, ret), mload(ret)) } revert("init failed"); }
    }

    fallback() external payable {
        address i = impl;
        assembly {
            calldatacopy(0, 0, calldatasize())
            let r := delegatecall(gas(), i, 0, calldatasize(), 0, 0)
            returndatacopy(0, 0, returndatasize())
            switch r
            case 0 { revert(0, returndatasize()) }
            default { return(0, returndatasize()) }
        }
    }

    receive() external payable {}
}
