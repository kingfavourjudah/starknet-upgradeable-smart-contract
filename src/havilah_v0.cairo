use starknet::class_hash::ClassHash;
use starknet::ContractAddress;

#[starknet::interface]
pub trait IHavilah<TContractState> {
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
}

#[starknet::contract]
pub mod HavilahV0 {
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
        owner: ContractAddress,
        balances: Map<ContractAddress, u256>,
        total_deposits: u256,
    }

    #[event]
    #[derive(Copy, Drop, Debug, PartialEq, starknet::Event)]
    pub enum Event {
        Upgraded: Upgraded,
        OwnershipTransferred: OwnershipTransferred,
        Deposited: Deposited,
        Withdrawn: Withdrawn,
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

    pub mod Errors {
        pub const NOT_OWNER: felt252 = 'Havilah: caller is not owner';
        pub const ZERO_ADDRESS: felt252 = 'Havilah: zero address';
        pub const ZERO_CLASS_HASH: felt252 = 'Havilah: zero class hash';
        pub const INSUFFICIENT_BALANCE: felt252 = 'Havilah: insufficient balance';
        pub const ZERO_AMOUNT: felt252 = 'Havilah: zero amount';
    }

    #[constructor]
    fn constructor(ref self: ContractState, initial_owner: ContractAddress) {
        assert(initial_owner.is_non_zero(), Errors::ZERO_ADDRESS);
        self.owner.write(initial_owner);
        self
            .emit(
                Event::OwnershipTransferred(
                    OwnershipTransferred {
                        previous_owner: Zero::zero(), new_owner: initial_owner,
                    },
                ),
            );
    }

    #[abi(embed_v0)]
    impl HavilahImpl of super::IHavilah<ContractState> {
        fn upgrade(ref self: ContractState, new_class_hash: ClassHash) {
            self.assert_only_owner();
            assert(new_class_hash.is_non_zero(), Errors::ZERO_CLASS_HASH);

            starknet::syscalls::replace_class_syscall(new_class_hash).unwrap_syscall();

            self.emit(Event::Upgraded(Upgraded { implementation: new_class_hash }));
        }

        fn version(self: @ContractState) -> u8 {
            0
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
            assert(amount > 0, Errors::ZERO_AMOUNT);

            let caller = get_caller_address();
            let current_balance = self.balances.read(caller);
            self.balances.write(caller, current_balance + amount);

            let total = self.total_deposits.read();
            self.total_deposits.write(total + amount);

            self.emit(Event::Deposited(Deposited { account: caller, amount }));
        }

        fn withdraw(ref self: ContractState, amount: u256) {
            assert(amount > 0, Errors::ZERO_AMOUNT);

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
            'Havilah Protocol V0'
        }
    }

    #[generate_trait]
    impl InternalImpl of InternalTrait {
        fn assert_only_owner(self: @ContractState) {
            let caller = get_caller_address();
            let owner = self.owner.read();
            assert(caller == owner, Errors::NOT_OWNER);
        }
    }
}
