-- Only needed with Config.AutoDatabase = false. The resource creates these tables itself otherwise.
CREATE TABLE IF NOT EXISTS rsg_phone_profiles (
    citizenid VARCHAR(12) NOT NULL PRIMARY KEY,
    phone VARCHAR(15) NOT NULL,
    settings TEXT NOT NULL,
    created INT NOT NULL,
    UNIQUE KEY phone (phone)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_handles (
    citizenid VARCHAR(12) NOT NULL PRIMARY KEY,
    handle VARCHAR(20) NOT NULL,
    UNIQUE KEY handle (handle)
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

CREATE TABLE IF NOT EXISTS rsg_phone_chirp_photos (
    chirp_id INT PRIMARY KEY,
    data MEDIUMTEXT NOT NULL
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

CREATE TABLE IF NOT EXISTS rsg_phone_invoices (
    id INT AUTO_INCREMENT PRIMARY KEY,
    from_cid VARCHAR(12) NOT NULL,
    from_name VARCHAR(60) NOT NULL,
    to_cid VARCHAR(12) NOT NULL,
    to_name VARCHAR(60) NOT NULL,
    amount INT NOT NULL,
    reason VARCHAR(80) NOT NULL,
    status VARCHAR(8) NOT NULL DEFAULT 'open',
    created INT NOT NULL,
    KEY from_cid (from_cid),
    KEY to_cid (to_cid)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_news (
    id INT AUTO_INCREMENT PRIMARY KEY,
    author VARCHAR(60) NOT NULL,
    author_cid VARCHAR(12) NOT NULL,
    title VARCHAR(80) NOT NULL,
    body VARCHAR(1500) NOT NULL,
    created INT NOT NULL
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_feather (
    id INT AUTO_INCREMENT PRIMARY KEY,
    citizenid VARCHAR(12) NOT NULL,
    handle VARCHAR(20) NOT NULL,
    body VARCHAR(200) NOT NULL,
    parent INT NOT NULL DEFAULT 0,
    created INT NOT NULL,
    KEY parent (parent),
    KEY citizenid (citizenid)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_feather_likes (
    post INT NOT NULL,
    citizenid VARCHAR(12) NOT NULL,
    PRIMARY KEY (post, citizenid)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_groups (
    id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(30) NOT NULL,
    created INT NOT NULL
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_group_members (
    grp INT NOT NULL,
    citizenid VARCHAR(12) NOT NULL,
    joined INT NOT NULL,
    PRIMARY KEY (grp, citizenid),
    KEY citizenid (citizenid)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_group_messages (
    id INT AUTO_INCREMENT PRIMARY KEY,
    grp INT NOT NULL,
    sender VARCHAR(15) NOT NULL,
    body VARCHAR(300) NOT NULL,
    sent INT NOT NULL,
    KEY grp (grp)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_photos (
    id INT AUTO_INCREMENT PRIMARY KEY,
    citizenid VARCHAR(12) NOT NULL,
    data MEDIUMTEXT NOT NULL,
    created INT NOT NULL,
    INDEX idx_phone_photos_cid (citizenid)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rsg_phone_friends (
    a VARCHAR(12) NOT NULL,
    b VARCHAR(12) NOT NULL,
    asker VARCHAR(12) NOT NULL,
    accepted TINYINT NOT NULL DEFAULT 0,
    share_a TINYINT NOT NULL DEFAULT 1,
    share_b TINYINT NOT NULL DEFAULT 1,
    created INT NOT NULL,
    PRIMARY KEY (a, b),
    KEY b (b)
) DEFAULT CHARSET=utf8mb4;
