// SPDX-License-Identifier: BSD-3-Clause
pragma solidity 0.8.36;

import {ITrexSuiteManager, TrexV5SuiteWiring} from "../src/profiles/TrexV5SuiteWiring.sol";

contract TrexV5RoleManagerFixture {
    mapping(uint64 => uint64) public roleAdmin;
    mapping(uint64 => mapping(address => bool)) public member;
    mapping(uint64 => uint256) public grantCount;

    function createDomain(string calldata) external pure returns (uint32) {
        return 17;
    }

    function assign(uint32, address) external pure {}

    function setTargetFunctionRole(address, bytes4[] calldata, uint64) external pure {}

    function setRoleAdmin(uint64 role, uint64 admin) external {
        roleAdmin[role] = admin;
    }

    function grantRole(uint64 role, address account, uint32 delay) external {
        require(delay == 0 && !member[role][account], "expected one immediate grant");
        member[role][account] = true;
        grantCount[role]++;
    }
}

contract TrexV5SuiteWiringTest {
    function testIssuerAdministrationIsLimitedToOperatingRoles() public {
        TrexV5RoleManagerFixture manager = new TrexV5RoleManagerFixture();
        address[5] memory proxies = [address(10), address(11), address(12), address(13), address(14)];
        address endpoint = address(20);
        address issuer = address(21);
        uint64 domain =
            uint64(TrexV5SuiteWiring.wire(ITrexSuiteManager(address(manager)), proxies, endpoint, issuer)) << 32;
        uint64 issuerAdmin = manager.roleAdmin(domain | 9);
        uint64 locked = manager.roleAdmin(domain | 3);
        require(issuerAdmin != locked, "distinct administration");
        require(manager.member(issuerAdmin, issuer) && manager.grantCount(issuerAdmin) == 1, "issuer admin holder");
        require(manager.roleAdmin(issuerAdmin) == issuerAdmin, "issuer admin maintains itself");
        require(manager.roleAdmin(locked) == locked && manager.grantCount(locked) == 0, "unheld locked admin");

        for (uint64 role = 1; role <= 17; ++role) {
            uint64 expected = role == 9 || role == 10 ? issuerAdmin : locked;
            require(manager.roleAdmin(domain | role) == expected, "role administrator");
        }
        for (uint64 role = 3; role <= 8; ++role) {
            require(manager.member(domain | role, endpoint) && manager.grantCount(domain | role) == 1, "endpoint role");
        }
    }
}
