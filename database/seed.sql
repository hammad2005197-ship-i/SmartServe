/* =====================================================================
   SMART SERVE — seed data. Run AFTER schema.sql.
   The admin account is NOT created here (its password must be hashed):
   run `npm run create-admin` from the backend folder.
   ===================================================================== */
SET NOCOUNT ON;

INSERT INTO Categories (Name, IconName, ProviderTopUpPrice, SortOrder, Description) VALUES
 (N'Electrician',               'electrical_services', 500, 1,  N'Wiring, fittings, DB boards, fault repair'),
 (N'Plumbing',                  'plumbing',            500, 2,  N'Leaks, pipes, taps, geysers, drainage'),
 (N'Painting',                  'format_paint',        500, 3,  N'Interior and exterior painting'),
 (N'Carpentry',                 'carpenter',           500, 4,  N'Doors, cabinets, furniture repair'),
 (N'Masonry',                   'foundation',          600, 5,  N'Brick, block and plaster work'),
 (N'Tile Installation',         'grid_on',             500, 6,  N'Floor and wall tiling'),
 (N'Roof Repair',               'roofing',             600, 7,  N'Roof leaks, slabs, sheets'),
 (N'Home Construction',         'home_work',          1500, 8,  N'Grey structure and complete construction'),
 (N'Home Renovation',           'construction',       1000, 9,  N'Full or partial home renovation'),
 (N'Kitchen Renovation',        'kitchen',             800, 10, N'Cabinets, counters, kitchen remodel'),
 (N'Bathroom Renovation',       'bathtub',             800, 11, N'Fittings, tiles, bathroom remodel'),
 (N'Interior Design',           'chair',               800, 12, N'Design, decor and space planning'),
 (N'AC Installation and Repair','ac_unit',             500, 13, N'Install, service, gas refill'),
 (N'Woodwork',                  'handyman',            500, 14, N'Custom woodwork and polish'),
 (N'Waterproofing',             'water_drop',          600, 15, N'Roof and wall waterproofing'),
 (N'Cleaning Services',         'cleaning_services',   300, 16, N'Deep cleaning, tank cleaning'),
 (N'General Maintenance',       'build',               300, 17, N'Small repairs and handyman jobs'),
 (N'Glass and Aluminum Work',   'window',              600, 18, N'Windows, partitions, glass doors'),
 (N'Steel Work',                'hardware',            600, 19, N'Gates, grills, railings'),
 (N'Ceiling Installation',      'layers',              600, 20, N'False ceiling, gypsum, PVC'),
 (N'Solar Panel Installation',  'solar_power',        1000, 21, N'Solar systems, inverters, batteries');

INSERT INTO CommissionSettings (Percentage) VALUES (10.00);

INSERT INTO PlatformSettings ([Key],[Value]) VALUES
 ('ProviderFreeMode',       'false'),   -- admin toggle: app FREE for providers
 ('FreeModeUntil',          ''),        -- optional ISO date; empty = until switched off
 ('ServiceActivationDays',  '30'),      -- validity of a paid service top-up
 ('ChatViolationLimit',     '3'),       -- violations before chat restriction
 ('ChatBlockHours',         '24');

INSERT INTO TermsVersions (Audience, Version, Content) VALUES
('customer','1.0', N'SMART SERVE — CUSTOMER TERMS AND CONDITIONS (v1.0)

1. Account responsibility: You are responsible for all activity on your account and for keeping your password secure.
2. Accurate information: You must provide a real name, a valid email address and phone number, and an accurate service address.
3. Identity verification: Your email address must be verified before you can book services.
4. Service quality: Smart Serve connects you with independent providers. Report any quality issue through the complaint system.
5. Payment policies: The service price is agreed between you and the provider. Pay only for work that has been agreed.
6. Platform commission: The platform charges providers a commission; customers are not charged a platform fee unless shown.
7. Privacy: Your location is shared only with the provider assigned to your order, and only after you choose to share it.
8. Chat restrictions: Sharing phone numbers, emails, WhatsApp or social media handles in chat is not allowed and is automatically blocked.
9. Complaints: Complaints are reviewed by the Smart Serve team. Fake complaints or reviews may lead to suspension.
10. Suspension and termination: Accounts that break these terms may be suspended or blocked.'),
('provider','1.0', N'SMART SERVE — SERVICE PROVIDER TERMS AND CONDITIONS (v1.0)

1. Account responsibility: You are responsible for your account, your work and the conduct of anyone working with you.
2. Accurate information: Your CNIC, selfie, experience and service location must be true and current.
3. Identity verification: Your CNIC and live selfie are reviewed by an administrator. Only approved providers receive orders.
4. Service quality: You must deliver services professionally, on time and as agreed with the customer.
5. Payment policies: Wallet top-ups are credited only after the administrator verifies your transaction. Fake receipts lead to a permanent block.
6. Platform commission: A commission (percentage set by the administrator) is deducted from your wallet for every completed order. A service activation fee may apply per service category, unless the platform is in free mode.
7. Privacy: Customer locations and details may be used only to complete the assigned order.
8. Chat restrictions: Sharing phone numbers, emails, WhatsApp or social media handles in chat is not allowed and is automatically blocked. Repeated attempts lead to restrictions.
9. Complaints: You must cooperate with complaint investigations.
10. Suspension and termination: The platform may suspend, temporarily block, permanently block or delete accounts that break these terms.');
