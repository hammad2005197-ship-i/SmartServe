/* =====================================================================
   SMART SERVE — Azure SQL Database / SQL Server schema
   Run this ONCE on an empty database (Azure Data Studio, SSMS, or
   `npm run db:init` from the backend folder).
   ===================================================================== */

SET NOCOUNT ON;

/* ---------- 1. Users (customers; every provider is also a user) ---------- */
CREATE TABLE Users (
    Id              INT IDENTITY(1,1) PRIMARY KEY,
    FullName        NVARCHAR(120)  NOT NULL,
    Email           NVARCHAR(255)  NOT NULL,
    Phone           NVARCHAR(20)   NULL,
    PasswordHash    NVARCHAR(255)  NULL,          -- NULL for Google-only accounts
    GoogleId        NVARCHAR(100)  NULL,
    ProfilePicture  NVARCHAR(500)  NULL,          -- blob path
    EmailVerified   BIT            NOT NULL DEFAULT 0,
    Status          NVARCHAR(20)   NOT NULL DEFAULT 'Active',
    ViolationCount  INT            NOT NULL DEFAULT 0,
    ChatBlockedUntil DATETIME2     NULL,
    IsReported      BIT            NOT NULL DEFAULT 0,
    LastLoginAt     DATETIME2      NULL,
    CreatedAt       DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    UpdatedAt       DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_Users_Email UNIQUE (Email),
    CONSTRAINT CK_Users_Status CHECK (Status IN ('Active','Suspended','Blocked'))
);
CREATE UNIQUE INDEX UX_Users_GoogleId ON Users(GoogleId) WHERE GoogleId IS NOT NULL;
CREATE UNIQUE INDEX UX_Users_Phone ON Users(Phone) WHERE Phone IS NOT NULL;

/* ---------- Email verification codes (replaces phone OTP) ---------- */
CREATE TABLE EmailVerificationCodes (
    Id          INT IDENTITY(1,1) PRIMARY KEY,
    UserId      INT           NOT NULL REFERENCES Users(Id) ON DELETE CASCADE,
    Purpose     NVARCHAR(20)  NOT NULL,           -- 'verify' | 'reset'
    CodeHash    NVARCHAR(255) NOT NULL,
    Attempts    INT           NOT NULL DEFAULT 0,
    ExpiresAt   DATETIME2     NOT NULL,
    UsedAt      DATETIME2     NULL,
    CreatedAt   DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_EVC_Purpose CHECK (Purpose IN ('verify','reset'))
);
CREATE INDEX IX_EVC_User ON EmailVerificationCodes(UserId, Purpose, CreatedAt DESC);

/* ---------- 3. Admins (separate from Users) ---------- */
CREATE TABLE Admins (
    Id           INT IDENTITY(1,1) PRIMARY KEY,
    FullName     NVARCHAR(120) NOT NULL,
    Email        NVARCHAR(255) NOT NULL UNIQUE,
    PasswordHash NVARCHAR(255) NOT NULL,
    IsActive     BIT           NOT NULL DEFAULT 1,
    LastLoginAt  DATETIME2     NULL,
    CreatedAt    DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);

/* ---------- 5. Categories (admin-managed services + provider top-up price) ---------- */
CREATE TABLE Categories (
    Id                 INT IDENTITY(1,1) PRIMARY KEY,
    Name               NVARCHAR(100)  NOT NULL UNIQUE,
    Description        NVARCHAR(500)  NULL,
    IconName           NVARCHAR(50)   NULL,
    ProviderTopUpPrice DECIMAL(12,2)  NOT NULL DEFAULT 0,  -- fee a provider pays to activate this service
    IsActive           BIT            NOT NULL DEFAULT 1,
    SortOrder          INT            NOT NULL DEFAULT 0,
    CreatedAt          DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    UpdatedAt          DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_Categories_Price CHECK (ProviderTopUpPrice >= 0)
);

/* ---------- 2. Providers ---------- */
CREATE TABLE Providers (
    Id               INT IDENTITY(1,1) PRIMARY KEY,
    UserId           INT            NOT NULL UNIQUE REFERENCES Users(Id) ON DELETE CASCADE,
    CnicNumber       NVARCHAR(15)   NOT NULL UNIQUE,      -- 12345-1234567-1
    CategoryId       INT            NOT NULL REFERENCES Categories(Id),
    Experience       NVARCHAR(30)   NOT NULL,
    ServiceLocation  NVARCHAR(200)  NOT NULL,
    Latitude         DECIMAL(9,6)   NULL,
    Longitude        DECIMAL(9,6)   NULL,
    Description      NVARCHAR(1000) NULL,
    Status           NVARCHAR(30)   NOT NULL DEFAULT 'Pending',
    BlockedUntil     DATETIME2      NULL,
    IsAvailable      BIT            NOT NULL DEFAULT 1,
    ServiceActiveUntil DATETIME2    NULL,                 -- paid activation (top-up price) validity
    CreatedAt        DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    UpdatedAt        DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_Providers_Status CHECK (Status IN ('Pending','Approved','Rejected','Suspended','TemporarilyBlocked','PermanentlyBlocked')),
    CONSTRAINT CK_Providers_Exp CHECK (Experience IN ('Less than 1 year','1-3 years','3-5 years','5-10 years','More than 10 years'))
);
CREATE INDEX IX_Providers_Category_Status ON Providers(CategoryId, Status);

/* ---------- 4. Services (provider's own priced services) ---------- */
CREATE TABLE Services (
    Id          INT IDENTITY(1,1) PRIMARY KEY,
    ProviderId  INT            NOT NULL REFERENCES Providers(Id) ON DELETE CASCADE,
    Title       NVARCHAR(120)  NOT NULL,
    Price       DECIMAL(12,2)  NOT NULL,
    Unit        NVARCHAR(30)   NOT NULL DEFAULT 'per job',
    IsActive    BIT            NOT NULL DEFAULT 1,
    CreatedAt   DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_Services_Price CHECK (Price >= 0)
);
CREATE INDEX IX_Services_Provider ON Services(ProviderId);

/* ---------- 6. ProviderDocuments (private blob paths) ---------- */
CREATE TABLE ProviderDocuments (
    Id          INT IDENTITY(1,1) PRIMARY KEY,
    ProviderId  INT           NOT NULL REFERENCES Providers(Id) ON DELETE CASCADE,
    DocType     NVARCHAR(20)  NOT NULL,
    BlobPath    NVARCHAR(500) NOT NULL,
    UploadedAt  DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_PD_Type CHECK (DocType IN ('CnicFront','CnicBack','Selfie')),
    CONSTRAINT UQ_PD UNIQUE (ProviderId, DocType)
);

/* ---------- 7. ProviderVerification (history of decisions) ---------- */
CREATE TABLE ProviderVerification (
    Id          INT IDENTITY(1,1) PRIMARY KEY,
    ProviderId  INT            NOT NULL REFERENCES Providers(Id) ON DELETE CASCADE,
    AdminId     INT            NULL REFERENCES Admins(Id),
    OldStatus   NVARCHAR(30)   NULL,
    NewStatus   NVARCHAR(30)   NOT NULL,
    Reason      NVARCHAR(500)  NULL,
    CreatedAt   DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME()
);

/* ---------- 8. Orders ---------- */
CREATE TABLE Orders (
    Id             INT IDENTITY(1,1) PRIMARY KEY,
    CustomerId     INT            NOT NULL REFERENCES Users(Id),
    ProviderId     INT            NOT NULL REFERENCES Providers(Id),
    CategoryId     INT            NOT NULL REFERENCES Categories(Id),
    Requirements   NVARCHAR(2000) NOT NULL,
    Address        NVARCHAR(300)  NOT NULL,
    Latitude       DECIMAL(9,6)   NULL,
    Longitude      DECIMAL(9,6)   NULL,
    BookingDate    DATE           NOT NULL,
    BookingTime    NVARCHAR(10)   NOT NULL,
    Amount         DECIMAL(12,2)  NULL,
    Status         NVARCHAR(20)   NOT NULL DEFAULT 'Pending',
    RejectReason   NVARCHAR(300)  NULL,
    CreatedAt      DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    UpdatedAt      DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    CompletedAt    DATETIME2      NULL,
    CONSTRAINT CK_Orders_Status CHECK (Status IN ('Pending','Accepted','Rejected','InProgress','Completed','Cancelled')),
    CONSTRAINT CK_Orders_Amount CHECK (Amount IS NULL OR Amount >= 0)
);
CREATE INDEX IX_Orders_Customer ON Orders(CustomerId, CreatedAt DESC);
CREATE INDEX IX_Orders_Provider ON Orders(ProviderId, Status);

/* ---------- 9. OrderImages ---------- */
CREATE TABLE OrderImages (
    Id        INT IDENTITY(1,1) PRIMARY KEY,
    OrderId   INT           NOT NULL REFERENCES Orders(Id) ON DELETE CASCADE,
    BlobPath  NVARCHAR(500) NOT NULL,
    CreatedAt DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);

/* ---------- 10. Reviews (one per completed order) ---------- */
CREATE TABLE Reviews (
    Id          INT IDENTITY(1,1) PRIMARY KEY,
    OrderId     INT            NOT NULL UNIQUE REFERENCES Orders(Id),
    CustomerId  INT            NOT NULL REFERENCES Users(Id),
    ProviderId  INT            NOT NULL REFERENCES Providers(Id),
    Stars       TINYINT        NOT NULL,
    Comment     NVARCHAR(1000) NULL,
    CreatedAt   DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_Reviews_Stars CHECK (Stars BETWEEN 1 AND 5)
);
CREATE INDEX IX_Reviews_Provider ON Reviews(ProviderId);

/* ---------- 11. Ratings (aggregate per provider) ---------- */
CREATE TABLE Ratings (
    ProviderId    INT           PRIMARY KEY REFERENCES Providers(Id) ON DELETE CASCADE,
    AverageRating DECIMAL(3,2)  NOT NULL DEFAULT 0,
    TotalReviews  INT           NOT NULL DEFAULT 0,
    UpdatedAt     DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);

/* ---------- 12. Complaints ---------- */
CREATE TABLE Complaints (
    Id           INT IDENTITY(1,1) PRIMARY KEY,
    UserId       INT            NOT NULL REFERENCES Users(Id),
    OrderId      INT            NULL REFERENCES Orders(Id),
    Subject      NVARCHAR(150)  NOT NULL,
    Description  NVARCHAR(2000) NOT NULL,
    ImagePath    NVARCHAR(500)  NULL,
    Status       NVARCHAR(20)   NOT NULL DEFAULT 'Submitted',
    AdminNote    NVARCHAR(1000) NULL,
    CreatedAt    DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    UpdatedAt    DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_Complaints_Status CHECK (Status IN ('Submitted','UnderReview','InProgress','Resolved','Rejected'))
);

/* ---------- 13. Chats (one per order) ---------- */
CREATE TABLE Chats (
    Id          INT IDENTITY(1,1) PRIMARY KEY,
    OrderId     INT       NOT NULL UNIQUE REFERENCES Orders(Id) ON DELETE CASCADE,
    CustomerId  INT       NOT NULL REFERENCES Users(Id),
    ProviderUserId INT    NOT NULL REFERENCES Users(Id),
    CreatedAt   DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME()
);

/* ---------- 14. Messages ---------- */
CREATE TABLE Messages (
    Id          BIGINT IDENTITY(1,1) PRIMARY KEY,
    ChatId      INT            NOT NULL REFERENCES Chats(Id) ON DELETE CASCADE,
    SenderId    INT            NOT NULL REFERENCES Users(Id),
    Body        NVARCHAR(2000) NULL,
    ImagePath   NVARCHAR(500)  NULL,
    Status      NVARCHAR(10)   NOT NULL DEFAULT 'Sent',
    DeliveredAt DATETIME2      NULL,
    ReadAt      DATETIME2      NULL,
    CreatedAt   DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_Messages_Status CHECK (Status IN ('Sent','Delivered','Read'))
);
CREATE INDEX IX_Messages_Chat ON Messages(ChatId, Id);

/* ---------- 15. Notifications ---------- */
CREATE TABLE Notifications (
    Id          BIGINT IDENTITY(1,1) PRIMARY KEY,
    UserId      INT            NOT NULL REFERENCES Users(Id) ON DELETE CASCADE,
    Title       NVARCHAR(150)  NOT NULL,
    Body        NVARCHAR(500)  NOT NULL,
    Type        NVARCHAR(40)   NOT NULL,
    RefId       INT            NULL,
    IsRead      BIT            NOT NULL DEFAULT 0,
    CreatedAt   DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME()
);
CREATE INDEX IX_Notifications_User ON Notifications(UserId, IsRead, CreatedAt DESC);

CREATE TABLE DeviceTokens (
    Id        INT IDENTITY(1,1) PRIMARY KEY,
    UserId    INT           NOT NULL REFERENCES Users(Id) ON DELETE CASCADE,
    Token     NVARCHAR(500) NOT NULL UNIQUE,
    UpdatedAt DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);

/* ---------- 16. Wallets ---------- */
CREATE TABLE Wallets (
    ProviderId     INT           PRIMARY KEY REFERENCES Providers(Id) ON DELETE CASCADE,
    Balance        DECIMAL(12,2) NOT NULL DEFAULT 0,      -- can go negative = commission due
    TotalEarnings  DECIMAL(12,2) NOT NULL DEFAULT 0,
    TotalCommission DECIMAL(12,2) NOT NULL DEFAULT 0,
    RowVer         ROWVERSION,
    UpdatedAt      DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);

/* ---------- 17. WalletTransactions (append-only ledger) ---------- */
CREATE TABLE WalletTransactions (
    Id           BIGINT IDENTITY(1,1) PRIMARY KEY,
    ProviderId   INT            NOT NULL REFERENCES Providers(Id) ON DELETE CASCADE,
    Type         NVARCHAR(30)   NOT NULL,
    Amount       DECIMAL(12,2)  NOT NULL,                -- signed
    BalanceAfter DECIMAL(12,2)  NOT NULL,
    RefType      NVARCHAR(30)   NULL,
    RefId        INT            NULL,
    Note         NVARCHAR(300)  NULL,
    CreatedAt    DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_WT_Type CHECK (Type IN ('TopUp','Commission','ServiceActivation','Adjustment','Refund'))
);
CREATE INDEX IX_WT_Provider ON WalletTransactions(ProviderId, CreatedAt DESC);
/* one commission debit per order — prevents double deduction */
CREATE UNIQUE INDEX UX_WT_Commission ON WalletTransactions(RefId) WHERE Type = 'Commission';

/* ---------- 18. CommissionSettings (history; latest row is current) ---------- */
CREATE TABLE CommissionSettings (
    Id          INT IDENTITY(1,1) PRIMARY KEY,
    Percentage  DECIMAL(5,2) NOT NULL,
    ChangedBy   INT          NULL REFERENCES Admins(Id),
    CreatedAt   DATETIME2    NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_CS_Pct CHECK (Percentage BETWEEN 0 AND 100)
);

/* ---------- Platform settings (FREE MODE for providers etc.) ---------- */
CREATE TABLE PlatformSettings (
    [Key]      NVARCHAR(60)  PRIMARY KEY,
    [Value]    NVARCHAR(500) NOT NULL,
    UpdatedBy  INT           NULL REFERENCES Admins(Id),
    UpdatedAt  DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);

/* ---------- 19. Payments (per completed order split) ---------- */
CREATE TABLE Payments (
    Id               INT IDENTITY(1,1) PRIMARY KEY,
    OrderId          INT           NOT NULL UNIQUE REFERENCES Orders(Id),
    ProviderId       INT           NOT NULL REFERENCES Providers(Id),
    OrderAmount      DECIMAL(12,2) NOT NULL,
    CommissionPct    DECIMAL(5,2)  NOT NULL,
    CommissionAmount DECIMAL(12,2) NOT NULL,
    ProviderAmount   DECIMAL(12,2) NOT NULL,
    FreeMode         BIT           NOT NULL DEFAULT 0,
    CreatedAt        DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);

/* ---------- 20. PaymentAccounts (admin receiving accounts) ---------- */
CREATE TABLE PaymentAccounts (
    Id                INT IDENTITY(1,1) PRIMARY KEY,
    Method            NVARCHAR(30)   NOT NULL,
    AccountHolderName NVARCHAR(120)  NOT NULL,
    AccountNumber     NVARCHAR(50)   NULL,
    MobileNumber      NVARCHAR(20)   NULL,
    BankName          NVARCHAR(100)  NULL,
    IBAN              NVARCHAR(34)   NULL,
    BranchInfo        NVARCHAR(200)  NULL,
    QrCodePath        NVARCHAR(500)  NULL,
    Instructions      NVARCHAR(1000) NULL,
    IsActive          BIT            NOT NULL DEFAULT 1,
    IsDefault         BIT            NOT NULL DEFAULT 0,
    IsDeleted         BIT            NOT NULL DEFAULT 0,
    CreatedAt         DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    UpdatedAt         DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_PA_Method CHECK (Method IN ('EasyPaisa','JazzCash','SadaPay','NayaPay','BankTransfer','Other'))
);
CREATE UNIQUE INDEX UX_PA_Default ON PaymentAccounts(IsDefault) WHERE IsDefault = 1 AND IsDeleted = 0;

/* ---------- 21. PaymentAccountChangeHistory ---------- */
CREATE TABLE PaymentAccountChangeHistory (
    Id         INT IDENTITY(1,1) PRIMARY KEY,
    AccountId  INT            NOT NULL REFERENCES PaymentAccounts(Id),
    AdminId    INT            NOT NULL REFERENCES Admins(Id),
    Action     NVARCHAR(20)   NOT NULL,
    OldData    NVARCHAR(MAX)  NULL,
    NewData    NVARCHAR(MAX)  NULL,
    CreatedAt  DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME()
);

/* ---------- 22. TopUpRequests ---------- */
CREATE TABLE TopUpRequests (
    Id             INT IDENTITY(1,1) PRIMARY KEY,
    ProviderId     INT            NOT NULL REFERENCES Providers(Id) ON DELETE CASCADE,
    AccountId      INT            NOT NULL REFERENCES PaymentAccounts(Id),
    Method         NVARCHAR(30)   NOT NULL,
    Amount         DECIMAL(12,2)  NOT NULL,
    TransactionId  NVARCHAR(60)   NOT NULL,
    ReceiptPath    NVARCHAR(500)  NOT NULL,
    Status         NVARCHAR(20)   NOT NULL DEFAULT 'Pending',
    RejectReason   NVARCHAR(300)  NULL,
    ReviewedBy     INT            NULL REFERENCES Admins(Id),
    ReviewedAt     DATETIME2      NULL,
    CreatedAt      DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_TU_Status CHECK (Status IN ('Pending','Approved','Rejected')),
    CONSTRAINT CK_TU_Amount CHECK (Amount > 0)
);
/* the same transaction ID can never be submitted twice for the same method */
CREATE UNIQUE INDEX UX_TU_Txn ON TopUpRequests(Method, TransactionId);

/* ---------- Terms versions + 23. TermsAcceptance ---------- */
CREATE TABLE TermsVersions (
    Id         INT IDENTITY(1,1) PRIMARY KEY,
    Audience   NVARCHAR(10)   NOT NULL,                 -- 'customer' | 'provider'
    Version    NVARCHAR(20)   NOT NULL,
    Content    NVARCHAR(MAX)  NOT NULL,
    IsCurrent  BIT            NOT NULL DEFAULT 1,
    CreatedAt  DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_TV_Aud CHECK (Audience IN ('customer','provider')),
    CONSTRAINT UQ_TV UNIQUE (Audience, Version)
);

CREATE TABLE TermsAcceptance (
    Id          INT IDENTITY(1,1) PRIMARY KEY,
    UserId      INT           NOT NULL REFERENCES Users(Id) ON DELETE CASCADE,
    Audience    NVARCHAR(10)  NOT NULL,
    Version     NVARCHAR(20)  NOT NULL,
    AcceptedAt  DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);

/* ---------- 24. ChatModerationLogs ---------- */
CREATE TABLE ChatModerationLogs (
    Id          BIGINT IDENTITY(1,1) PRIMARY KEY,
    ChatId      INT            NOT NULL REFERENCES Chats(Id) ON DELETE CASCADE,
    UserId      INT            NOT NULL REFERENCES Users(Id),
    BlockedText NVARCHAR(2000) NOT NULL,
    Reasons     NVARCHAR(300)  NOT NULL,
    CreatedAt   DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME()
);

/* ---------- 25. AdminAuditLogs ---------- */
CREATE TABLE AdminAuditLogs (
    Id          BIGINT IDENTITY(1,1) PRIMARY KEY,
    AdminId     INT            NULL REFERENCES Admins(Id),
    Action      NVARCHAR(60)   NOT NULL,
    TargetType  NVARCHAR(40)   NULL,
    TargetId    INT            NULL,
    Details     NVARCHAR(MAX)  NULL,
    CreatedAt   DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME()
);
CREATE INDEX IX_Audit_Created ON AdminAuditLogs(CreatedAt DESC);
