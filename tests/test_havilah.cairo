use starknet::ContractAddress;
use starknet::class_hash::ClassHash;
use snforge_std::{
    declare, ContractClassTrait, DeclareResultTrait, start_cheat_caller_address,
    stop_cheat_caller_address,
};

use havilah_upgradeable::havilah_v0::{IHavilahDispatcher, IHavilahDispatcherTrait};
use havilah_upgradeable::havilah_v1::{IHavilahV1Dispatcher, IHavilahV1DispatcherTrait};

fn OWNER() -> ContractAddress {
    starknet::contract_address_const::<'OWNER'>()
}

fn USER() -> ContractAddress {
    starknet::contract_address_const::<'USER'>()
}

fn ADMIN() -> ContractAddress {
    starknet::contract_address_const::<'ADMIN'>()
}

fn deploy_v0() -> (ContractAddress, IHavilahDispatcher) {
    let contract = declare("HavilahV0").unwrap().contract_class();
    let constructor_calldata = array![OWNER().into()];
    let (contract_address, _) = contract.deploy(@constructor_calldata).unwrap();
    let dispatcher = IHavilahDispatcher { contract_address };
    (contract_address, dispatcher)
}

fn get_v1_class_hash() -> ClassHash {
    let contract = declare("HavilahV1").unwrap().contract_class();
    *contract.class_hash
}

// ==================== V0 Tests ====================

#[test]
fn test_v0_deployment() {
    let (_, dispatcher) = deploy_v0();

    assert(dispatcher.version() == 0, 'Version should be 0');
    assert(dispatcher.owner() == OWNER(), 'Owner should be set');
    assert(dispatcher.get_name() == 'Havilah Protocol V0', 'Name mismatch');
    assert(dispatcher.get_total_deposits() == 0, 'Total should be 0');
}

#[test]
fn test_v0_deposit() {
    let (contract_address, dispatcher) = deploy_v0();

    start_cheat_caller_address(contract_address, USER());
    dispatcher.deposit(1000);
    stop_cheat_caller_address(contract_address);

    assert(dispatcher.get_balance(USER()) == 1000, 'Balance mismatch');
    assert(dispatcher.get_total_deposits() == 1000, 'Total mismatch');
}

#[test]
fn test_v0_withdraw() {
    let (contract_address, dispatcher) = deploy_v0();

    start_cheat_caller_address(contract_address, USER());
    dispatcher.deposit(1000);
    dispatcher.withdraw(400);
    stop_cheat_caller_address(contract_address);

    assert(dispatcher.get_balance(USER()) == 600, 'Balance mismatch after withdraw');
    assert(dispatcher.get_total_deposits() == 600, 'Total mismatch after withdraw');
}

#[test]
#[should_panic(expected: 'Havilah: insufficient balance')]
fn test_v0_withdraw_insufficient() {
    let (contract_address, dispatcher) = deploy_v0();

    start_cheat_caller_address(contract_address, USER());
    dispatcher.deposit(100);
    dispatcher.withdraw(200);
    stop_cheat_caller_address(contract_address);
}

#[test]
fn test_v0_transfer_ownership() {
    let (contract_address, dispatcher) = deploy_v0();

    start_cheat_caller_address(contract_address, OWNER());
    dispatcher.transfer_ownership(USER());
    stop_cheat_caller_address(contract_address);

    assert(dispatcher.owner() == USER(), 'Ownership not transferred');
}

#[test]
#[should_panic(expected: 'Havilah: caller is not owner')]
fn test_v0_transfer_ownership_not_owner() {
    let (contract_address, dispatcher) = deploy_v0();

    start_cheat_caller_address(contract_address, USER());
    dispatcher.transfer_ownership(USER());
    stop_cheat_caller_address(contract_address);
}

// ==================== Upgrade Tests ====================

#[test]
fn test_upgrade_to_v1() {
    let (contract_address, dispatcher_v0) = deploy_v0();
    let v1_class_hash = get_v1_class_hash();

    // Deposit before upgrade
    start_cheat_caller_address(contract_address, USER());
    dispatcher_v0.deposit(5000);
    stop_cheat_caller_address(contract_address);

    assert(dispatcher_v0.version() == 0, 'Should be V0 before upgrade');
    assert(dispatcher_v0.get_balance(USER()) == 5000, 'Balance before upgrade');

    // Upgrade to V1
    start_cheat_caller_address(contract_address, OWNER());
    dispatcher_v0.upgrade(v1_class_hash);
    stop_cheat_caller_address(contract_address);

    // Create V1 dispatcher for same address
    let dispatcher_v1 = IHavilahV1Dispatcher { contract_address };

    // Verify upgrade
    assert(dispatcher_v1.version() == 1, 'Should be V1 after upgrade');
    assert(dispatcher_v1.get_name() == 'Havilah Protocol V1', 'Name should be V1');

    // Verify storage persistence
    assert(dispatcher_v1.get_balance(USER()) == 5000, 'Balance should persist');
    assert(dispatcher_v1.owner() == OWNER(), 'Owner should persist');
}

#[test]
#[should_panic(expected: 'Havilah: caller is not owner')]
fn test_upgrade_not_owner() {
    let (contract_address, dispatcher) = deploy_v0();
    let v1_class_hash = get_v1_class_hash();

    start_cheat_caller_address(contract_address, USER());
    dispatcher.upgrade(v1_class_hash);
    stop_cheat_caller_address(contract_address);
}

// ==================== V1 Feature Tests ====================

#[test]
fn test_v1_pause_unpause() {
    let (contract_address, dispatcher_v0) = deploy_v0();
    let v1_class_hash = get_v1_class_hash();

    // Upgrade to V1
    start_cheat_caller_address(contract_address, OWNER());
    dispatcher_v0.upgrade(v1_class_hash);
    stop_cheat_caller_address(contract_address);

    let dispatcher_v1 = IHavilahV1Dispatcher { contract_address };

    assert(!dispatcher_v1.is_paused(), 'Should not be paused initially');

    // Pause
    start_cheat_caller_address(contract_address, OWNER());
    dispatcher_v1.pause();
    stop_cheat_caller_address(contract_address);

    assert(dispatcher_v1.is_paused(), 'Should be paused');

    // Unpause
    start_cheat_caller_address(contract_address, OWNER());
    dispatcher_v1.unpause();
    stop_cheat_caller_address(contract_address);

    assert(!dispatcher_v1.is_paused(), 'Should not be paused');
}

#[test]
#[should_panic(expected: 'Havilah: contract is paused')]
fn test_v1_deposit_when_paused() {
    let (contract_address, dispatcher_v0) = deploy_v0();
    let v1_class_hash = get_v1_class_hash();

    // Upgrade and pause
    start_cheat_caller_address(contract_address, OWNER());
    dispatcher_v0.upgrade(v1_class_hash);
    stop_cheat_caller_address(contract_address);

    let dispatcher_v1 = IHavilahV1Dispatcher { contract_address };

    start_cheat_caller_address(contract_address, OWNER());
    dispatcher_v1.pause();
    stop_cheat_caller_address(contract_address);

    // Try to deposit while paused
    start_cheat_caller_address(contract_address, USER());
    dispatcher_v1.deposit(1000);
    stop_cheat_caller_address(contract_address);
}

#[test]
fn test_v1_max_withdrawal() {
    let (contract_address, dispatcher_v0) = deploy_v0();
    let v1_class_hash = get_v1_class_hash();

    // Deposit before upgrade
    start_cheat_caller_address(contract_address, USER());
    dispatcher_v0.deposit(10000);
    stop_cheat_caller_address(contract_address);

    // Upgrade
    start_cheat_caller_address(contract_address, OWNER());
    dispatcher_v0.upgrade(v1_class_hash);
    stop_cheat_caller_address(contract_address);

    let dispatcher_v1 = IHavilahV1Dispatcher { contract_address };

    // Set max withdrawal
    start_cheat_caller_address(contract_address, OWNER());
    dispatcher_v1.set_max_withdrawal(500);
    stop_cheat_caller_address(contract_address);

    assert(dispatcher_v1.get_max_withdrawal() == 500, 'Max withdrawal mismatch');

    // Withdraw within limit
    start_cheat_caller_address(contract_address, USER());
    dispatcher_v1.withdraw(500);
    stop_cheat_caller_address(contract_address);

    assert(dispatcher_v1.get_balance(USER()) == 9500, 'Balance after withdrawal');
}

#[test]
#[should_panic(expected: 'Havilah: exceeds max withdrawal')]
fn test_v1_exceeds_max_withdrawal() {
    let (contract_address, dispatcher_v0) = deploy_v0();
    let v1_class_hash = get_v1_class_hash();

    // Deposit before upgrade
    start_cheat_caller_address(contract_address, USER());
    dispatcher_v0.deposit(10000);
    stop_cheat_caller_address(contract_address);

    // Upgrade
    start_cheat_caller_address(contract_address, OWNER());
    dispatcher_v0.upgrade(v1_class_hash);
    stop_cheat_caller_address(contract_address);

    let dispatcher_v1 = IHavilahV1Dispatcher { contract_address };

    // Set max withdrawal
    start_cheat_caller_address(contract_address, OWNER());
    dispatcher_v1.set_max_withdrawal(500);
    stop_cheat_caller_address(contract_address);

    // Try to withdraw more than limit
    start_cheat_caller_address(contract_address, USER());
    dispatcher_v1.withdraw(1000);
    stop_cheat_caller_address(contract_address);
}

#[test]
fn test_v1_admin_management() {
    let (contract_address, dispatcher_v0) = deploy_v0();
    let v1_class_hash = get_v1_class_hash();

    // Upgrade
    start_cheat_caller_address(contract_address, OWNER());
    dispatcher_v0.upgrade(v1_class_hash);
    stop_cheat_caller_address(contract_address);

    let dispatcher_v1 = IHavilahV1Dispatcher { contract_address };

    // Owner is always admin
    assert(dispatcher_v1.is_admin(OWNER()), 'Owner should be admin');
    assert(!dispatcher_v1.is_admin(ADMIN()), 'ADMIN should not be admin yet');

    // Add admin
    start_cheat_caller_address(contract_address, OWNER());
    dispatcher_v1.add_admin(ADMIN());
    stop_cheat_caller_address(contract_address);

    assert(dispatcher_v1.is_admin(ADMIN()), 'ADMIN should be admin now');

    // Admin can pause
    start_cheat_caller_address(contract_address, ADMIN());
    dispatcher_v1.pause();
    stop_cheat_caller_address(contract_address);

    assert(dispatcher_v1.is_paused(), 'Admin should pause');

    // Only owner can unpause
    start_cheat_caller_address(contract_address, OWNER());
    dispatcher_v1.unpause();
    stop_cheat_caller_address(contract_address);

    // Remove admin
    start_cheat_caller_address(contract_address, OWNER());
    dispatcher_v1.remove_admin(ADMIN());
    stop_cheat_caller_address(contract_address);

    assert(!dispatcher_v1.is_admin(ADMIN()), 'ADMIN should be removed');
}
