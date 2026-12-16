import FactoryKit

extension Container {
    var authService: Factory<AuthService> {
        self { FirebaseAuthService() }.singleton
    }

    var profileRepository: Factory<ProfileRepository> {
        self { FirestoreProfileRepository() }.singleton
    }

    var groupRepository: Factory<GroupRepository> {
        self { FirestoreGroupRepository() }.singleton
    }

    var groupPaymentRepository: Factory<GroupPaymentRepository> {
        self { FirestoreGroupPaymentRepository() }.singleton
    }

    var groupImageStore: Factory<GroupImageStore> {
        self { FirebaseGroupImageStore() }.singleton
    }

    var invitationRepository: Factory<InvitationRepository> {
        self { FirestoreInvitationRepository() }.singleton
    }

    var peopleRepository: Factory<PeopleRepository> {
        self { FirestorePeopleRepository() }.singleton
    }

    var inviteRepository: Factory<InviteRepository> {
        self { FirebaseInviteRepository() }.singleton
    }

    var groupCurrencyService: Factory<GroupCurrencyService> {
        self { FirebaseGroupCurrencyService() }.singleton
    }

    var membershipService: Factory<MembershipService> {
        self { FirebaseMembershipService() }.singleton
    }

    var chatRepository: Factory<ChatRepository> {
        self { FirestoreChatRepository() }.singleton
    }

    /// App-wide, so a refused message outlives its squabble's page.
    @MainActor var chatOutbox: Factory<ChatOutbox> {
        self { @MainActor in ChatOutbox() }.singleton
    }

    var billRepository: Factory<BillRepository> {
        self { FirestoreBillRepository() }.singleton
    }

    var settlementRepository: Factory<SettlementRepository> {
        self { FirestoreSettlementRepository() }.singleton
    }

    var reminderRepository: Factory<ReminderRepository> {
        self { FirestoreReminderRepository() }.singleton
    }

    var duelRepository: Factory<DuelRepository> {
        self { FirebaseDuelRepository() }.singleton
    }

    var ratesRepository: Factory<RatesRepository> {
        self { FirestoreRatesRepository() }.singleton
    }

    var avatarStore: Factory<AvatarStore> {
        self { FirebaseAvatarStore() }.singleton
    }

    var connectivityMonitor: Factory<ConnectivityMonitor> {
        self { NetworkPathConnectivityMonitor() }.singleton
    }

    var onDeviceReceiptReader: Factory<ReceiptReader> {
        self { OnDeviceReceiptReader() }.singleton
    }

    var cloudReceiptReader: Factory<ReceiptReader> {
        self { CloudReceiptReader() }.singleton
    }

    var receiptUsageRepository: Factory<ReceiptUsageRepository> {
        self { FirestoreReceiptUsageRepository() }.singleton
    }

    var squabbleCreatedSound: Factory<SquabbleCreatedSoundPlaying> {
        self { SquabbleCreatedSoundPlayer() }.singleton
    }
}
