use starknet::class_hash::ClassHash;
use starknet::ContractAddress;

#[starknet::interface]
pub trait IHavilahV1<TContractState> {
    // Upgrade functionality
    fn upgrade(ref self: TContractState, new_class_hash: ClassHash);
    fn version(self: @TContractState) -> u8;

    // Ownership
    fn owner(self: @TContractState) -> ContractAddress;
    fn transfer_ownership(ref self: TContractState, new_owner: ContractAddress);

    // Treasury functionality
    fn deposit(ref self: TContractState, amount: u256);
    fn withdraw(ref self: TContractState, amount: u256);
    fn get_balance(self: @TContractState, account: ContractAddress) -> u256;
    fn get_total_deposits(self: @TContractState) -> u256;

    // Protocol info
    fn get_name(self: @TContractState) -> felt252;

    // V1 Enhanced Features - Pausability
    fn pause(ref self: TContractState);
    fn unpause(ref self: TContractState);
    fn is_paused(self: @TContractState) -> bool;

    // V1 Enhanced Features - Withdrawal limits
    fn set_max_withdrawal(ref self: TContractState, max_amount: u256);
    fn get_max_withdrawal(self: @TContractState) -> u256;

    // V1 Enhanced Features - Admin management
    fn add_admin(ref self: TContractState, admin: ContractAddress);
    fn remove_admin(ref self: TContractState, admin: ContractAddress);
    fn is_admin(self: @TContractState, account: ContractAddress) -> bool;
}

#[starknet::contract]
pub mod HavilahV1 {
    use starknet::class_hash::ClassHash;
    use starknet::ContractAddress;
    use starknet::storage::{
        Map, StorageMapReadAccess, StorageMapWriteAccess, StoragePointerReadAccess,
        StoragePointerWriteAccess,
    };
    use starknet::get_caller_address;
    use starknet::SyscallResultTrait;
    use core::num::traits::Zero;

    #[storage]
    struct Storage {
        // V0 storage (must remain in same order for upgrade compatibility)
        owner: ContractAddress,
        balances: Map<ContractAddress, u256>,
        total_deposits: u256,
        // V1 new storage slots
        paused: bool,
        max_withdrawal: u256,
        admins: Map<ContractAddress, bool>,
    }

    #[event]
    #[derive(Copy, Drop, Debug, PartialEq, starknet::Event)]
    pub enum Event {
        Upgraded: Upgraded,
        OwnershipTransferred: OwnershipTransferred,
        Deposited: Deposited,
        Withdrawn: Withdrawn,
        Paused: Paused,
        Unpaused: Unpaused,
        MaxWithdrawalUpdated: MaxWithdrawalUpdated,
        AdminAdded: AdminAdded,
        AdminRemoved: AdminRemoved,
    }

    #[derive(Copy, Drop, Debug, PartialEq, starknet::Event)]
    pub struct Upgraded {
        pub implementation: ClassHash,
    }

    #[derive(Copy, Drop, Debug, PartialEq, starknet::Event)]
    pub struct OwnershipTransferred {
        pub previous_owner: ContractAddress,
        pub new_owner: ContractAddress,
    }

    #[derive(Copy, Drop, Debug, PartialEq, starknet::Event)]
    pub struct Deposited {
        pub account: ContractAddress,
        pub amount: u256,
    }

    #[derive(Copy, Drop, Debug, PartialEq, starknet::Event)]
    pub struct Withdrawn {
        pub account: ContractAddress,
        pub amount: u256,
    }

    #[derive(Copy, Drop, Debug, PartialEq, starknet::Event)]
    pub struct Paused {
        pub by: ContractAddress,
    }

    #[derive(Copy, Drop, Debug, PartialEq, starknet::Event)]
    pub struct Unpaused {
        pub by: ContractAddress,
    }

    #[derive(Copy, Drop, Debug, PartialEq, starknet::Event)]
    pub struct MaxWithdrawalUpdated {
        pub old_max: u256,
        pub new_max: u256,
    }

    #[derive(Copy, Drop, Debug, PartialEq, starknet::Event)]
    pub struct AdminAdded {
        pub admin: ContractAddress,
    }

    #[derive(Copy, Drop, Debug, PartialEq, starknet::Event)]
    pub struct AdminRemoved {
        pub admin: ContractAddress,
    }

    pub mod Errors {
        pub const NOT_OWNER: felt252 = 'Havilah: caller is not owner';
        pub const NOT_ADMIN: felt252 = 'Havilah: caller is not admin';
        pub const ZERO_ADDRESS: felt252 = 'Havilah: zero address';
        pub const ZERO_CLASS_HASH: felt252 = 'Havilah: zero class hash';
        pub const INSUFFICIENT_BALANCE: felt252 = 'Havilah: insufficient balance';
        pub const ZERO_AMOUNT: felt252 = 'Havilah: zero amount';
        pub const CONTRACT_PAUSED: felt252 = 'Havilah: contract is paused';
        pub const CONTRACT_NOT_PAUSED: felt252 = 'Havilah: contract not paused';
        pub const EXCEEDS_MAX_WITHDRAWAL: felt252 = 'Havilah: exceeds max withdrawal';
        pub const ALREADY_ADMIN: felt252 = 'Havilah: already admin';
        pub const NOT_AN_ADMIN: felt252 = 'Havilah: not an admin';
    }

    // Note: No constructor needed for upgrade - storage persists from V0
    // If deploying fresh, use a separate initializer pattern

    #[abi(embed_v0)]
    impl HavilahV1Impl of super::IHavilahV1<ContractState> {
        fn upgrade(ref self: ContractState, new_class_hash: ClassHash) {
            self.assert_only_owner();
            assert(new_class_hash.is_non_zero(), Errors::ZERO_CLASS_HASH);

            starknet::syscalls::replace_class_syscall(new_class_hash).unwrap_syscall();

            self.emit(Event::Upgraded(Upgraded { implementation: new_class_hash }));
        }

        fn version(self: @ContractState) -> u8 {
            1
        }

        fn owner(self: @ContractState) -> ContractAddress {
            self.owner.read()
        }

        fn transfer_ownership(ref self: ContractState, new_owner: ContractAddress) {
            self.assert_only_owner();
            assert(new_owner.is_non_zero(), Errors::ZERO_ADDRESS);

            let previous_owner = self.owner.read();
            self.owner.write(new_owner);

            self.emit(Event::OwnershipTransferred(OwnershipTransferred { previous_owner, new_owner }));
        }

        fn deposit(ref self: ContractState, amount: u256) {
            self.assert_not_paused();
            assert(amount > 0, Errors::ZERO_AMOUNT);

            let caller = get_caller_address();
            let current_balance = self.balances.read(caller);
            self.balances.write(caller, current_balance + amount);

            let total = self.total_deposits.read();
            self.total_deposits.write(total + amount);

            self.emit(Event::Deposited(Deposited { account: caller, amount }));
        }

        fn withdraw(ref self: ContractState, amount: u256) {
            self.assert_not_paused();
            assert(amount > 0, Errors::ZERO_AMOUNT);

            // V1: Check withdrawal limit
            let max_withdrawal = self.max_withdrawal.read();
            if max_withdrawal > 0 {
                assert(amount <= max_withdrawal, Errors::EXCEEDS_MAX_WITHDRAWAL);
            }

            let caller = get_caller_address();
            let current_balance = self.balances.read(caller);
            assert(current_balance >= amount, Errors::INSUFFICIENT_BALANCE);

            self.balances.write(caller, current_balance - amount);

            let total = self.total_deposits.read();
            self.total_deposits.write(total - amount);

            self.emit(Event::Withdrawn(Withdrawn { account: caller, amount }));
        }

        fn get_balance(self: @ContractState, account: ContractAddress) -> u256 {
            self.balances.read(account)
        }

        fn get_total_deposits(self: @ContractState) -> u256 {
            self.total_deposits.read()
        }

        fn get_name(self: @ContractState) -> felt252 {
            'Havilah Protocol V1'
        }

        // V1 Enhanced Features - Pausability
        fn pause(ref self: ContractState) {
            self.assert_only_admin();
            assert(!self.paused.read(), Errors::CONTRACT_PAUSED);

            self.paused.write(true);
            self.emit(Event::Paused(Paused { by: get_caller_address() }));
        }

        fn unpause(ref self: ContractState) {
            self.assert_only_owner();
            assert(self.paused.read(), Errors::CONTRACT_NOT_PAUSED);

            self.paused.write(false);
            self.emit(Event::Unpaused(Unpaused { by: get_caller_address() }));
        }

        fn is_paused(self: @ContractState) -> bool {
            self.paused.read()
        }

        // V1 Enhanced Features - Withdrawal limits
        fn set_max_withdrawal(ref self: ContractState, max_amount: u256) {
            self.assert_only_owner();

            let old_max = self.max_withdrawal.read();
            self.max_withdrawal.write(max_amount);

            self.emit(Event::MaxWithdrawalUpdated(MaxWithdrawalUpdated { old_max, new_max: max_amount }));
        }

        fn get_max_withdrawal(self: @ContractState) -> u256 {
            self.max_withdrawal.read()
        }

        // V1 Enhanced Features - Admin management
        fn add_admin(ref self: ContractState, admin: ContractAddress) {
            self.assert_only_owner();
            assert(admin.is_non_zero(), Errors::ZERO_ADDRESS);
            assert(!self.admins.read(admin), Errors::ALREADY_ADMIN);

            self.admins.write(admin, true);
            self.emit(Event::AdminAdded(AdminAdded { admin }));
        }

        fn remove_admin(ref self: ContractState, admin: ContractAddress) {
            self.assert_only_owner();
            assert(self.admins.read(admin), Errors::NOT_AN_ADMIN);

            self.admins.write(admin, false);
            self.emit(Event::AdminRemoved(AdminRemoved { admin }));
        }

        fn is_admin(self: @ContractState, account: ContractAddress) -> bool {
            // Owner is always an admin
            if account == self.owner.read() {
                return true;
            }
            self.admins.read(account)
        }
    }

    #[generate_trait]
    impl InternalImpl of InternalTrait {
        fn assert_only_owner(self: @ContractState) {
            let caller = get_caller_address();
            let owner = self.owner.read();
            assert(caller == owner, Errors::NOT_OWNER);
        }

        fn assert_only_admin(self: @ContractState) {
            let caller = get_caller_address();
            let owner = self.owner.read();
            // Owner is always admin
            if caller == owner {
                return;
            }
            assert(self.admins.read(caller), Errors::NOT_ADMIN);
        }

        fn assert_not_paused(self: @ContractState) {
            assert(!self.paused.read(), Errors::CONTRACT_PAUSED);
        }
    }
}
