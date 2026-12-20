-- Only needed with Config.AutoDatabase = false. The resource creates these tables itself otherwise.
CREATE TABLE IF NOT EXISTS rsg_phone_profiles (
    citizenid VARCHAR(12) NOT NULL PRIMARY KEY,
    phone VARCHAR(15) NOT NULL,
    settings TEXT NOT NULL,
    created INT NOT NULL,
    UNIQUE KEY phone (phone)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_contacts (
    id INT AUTO_INCREMENT PRIMARY KEY,
    citizenid VARCHAR(12) NOT NULL,
    name VARCHAR(24) NOT NULL,
    number VARCHAR(15) NOT NULL,
    UNIQUE KEY owner_number (citizenid, number)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_messages (
    id INT AUTO_INCREMENT PRIMARY KEY,
    sender VARCHAR(15) NOT NULL,
    receiver VARCHAR(15) NOT NULL,
    body VARCHAR(1200) NOT NULL,
    sent INT NOT NULL,
    is_read TINYINT NOT NULL DEFAULT 0,
    KEY sender (sender),
    KEY receiver (receiver)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_mails (
    id INT AUTO_INCREMENT PRIMARY KEY,
    citizenid VARCHAR(12) NOT NULL,
    sender VARCHAR(40) NOT NULL,
    subject VARCHAR(80) NOT NULL,
    body TEXT NOT NULL,
    sent INT NOT NULL,
    is_read TINYINT NOT NULL DEFAULT 0,
    KEY citizenid (citizenid)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_chirps (
    id INT AUTO_INCREMENT PRIMARY KEY,
    citizenid VARCHAR(12) NOT NULL,
    handle VARCHAR(20) NOT NULL,
    body VARCHAR(800) NOT NULL,
    created INT NOT NULL
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_transactions (
    id INT AUTO_INCREMENT PRIMARY KEY,
    citizenid VARCHAR(12) NOT NULL,
    kind VARCHAR(4) NOT NULL,
    amount INT NOT NULL,
    number VARCHAR(15) NOT NULL,
    created INT NOT NULL,
    KEY citizenid (citizenid)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_calls (
    id INT AUTO_INCREMENT PRIMARY KEY,
    citizenid VARCHAR(12) NOT NULL,
    number VARCHAR(15) NOT NULL,
    kind VARCHAR(8) NOT NULL,
    duration INT NOT NULL DEFAULT 0,
    created INT NOT NULL,
    KEY citizenid (citizenid)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_media (
    id INT AUTO_INCREMENT PRIMARY KEY,
    citizenid VARCHAR(12) NOT NULL,
    file VARCHAR(40) NOT NULL,
    kind VARCHAR(5) NOT NULL,
    bytes INT NOT NULL,
    created INT NOT NULL,
    KEY owner (citizenid),
    UNIQUE KEY file (file)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_notes (
    id INT AUTO_INCREMENT PRIMARY KEY,
    citizenid VARCHAR(12) NOT NULL,
    title VARCHAR(60) NOT NULL,
    body VARCHAR(2000) NOT NULL,
    updated INT NOT NULL,
    KEY owner (citizenid)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_events (
    id INT AUTO_INCREMENT PRIMARY KEY,
    citizenid VARCHAR(12) NOT NULL,
    title VARCHAR(60) NOT NULL,
    day CHAR(10) NOT NULL,
    at VARCHAR(5) NOT NULL DEFAULT '',
    KEY owner_day (citizenid, day)
) DEFAULT CHARSET=utf8mb4;
