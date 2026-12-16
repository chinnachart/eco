-- SagaECO MySQL 5.7 schema
-- Derived only from the C# sources (SagaDB/MySQLAccountDB.cs, SagaDB/MySQLActorDB.cs,
-- SagaLib/SagaLib/MySQLConnectivity.cs, SagaLib/SagaLib/Logger.cs, SagaMap/MapServer.cs).
-- Column types follow the hard casts used on DataRow values (MySql.Data):
--   byte -> TINYINT(3) UNSIGNED (never TINYINT(1): MySql.Data returns that as bool)
--   short -> SMALLINT, ushort -> SMALLINT UNSIGNED, int -> INT, uint -> INT UNSIGNED,
--   DateTime -> DATETIME, byte[] -> BLOB family, string -> VARCHAR/TEXT.
-- No stored procedures/functions are used by the server.

SET NAMES utf8;

-- ---------------------------------------------------------------------------
-- login  (MySQLAccountDB.GetUser/CheckPassword/WriteUser, MySQLActorDB.GetVShop/SaveVShop)
-- Accounts are never created by the server; insert rows manually.
-- password: CheckPassword computes SHA1("<frontword><password.ToLower()><backword>")
--   and compares it to the hex string sent by the client. Store the lowercase
--   MD5 hex of the plaintext password (what the ECO client hashes).
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `login` (
  `account_id`        INT UNSIGNED        NOT NULL AUTO_INCREMENT,  -- (int)(uint)
  `username`          VARCHAR(32)         NOT NULL,
  `password`          VARCHAR(64)         NOT NULL DEFAULT '',      -- (string)
  `deletepass`        VARCHAR(64)         NOT NULL DEFAULT '',      -- (string)
  `gmlevel`           TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,       -- (byte)
  `bank`              INT UNSIGNED        NOT NULL DEFAULT 0,       -- (uint)
  `banned`            TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,       -- (byte)==1
  `lastip`            VARCHAR(64)         NOT NULL DEFAULT '',      -- written only
  `vshop_points`      INT UNSIGNED        NOT NULL DEFAULT 0,       -- (uint)
  `used_vshop_points` INT UNSIGNED        NOT NULL DEFAULT 0,       -- (uint)
  PRIMARY KEY (`account_id`),
  UNIQUE KEY `uk_login_username` (`username`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- ---------------------------------------------------------------------------
-- char  (CreateChar uses INSERT ... ; SELECT LAST_INSERT_ID() -> char_id auto-increment)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `char` (
  `char_id`            INT UNSIGNED        NOT NULL AUTO_INCREMENT,  -- (uint)
  `account_id`         INT UNSIGNED        NOT NULL DEFAULT 0,       -- (uint), (int)(uint)
  `name`               VARCHAR(64)         NOT NULL DEFAULT '',
  `race`               TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,
  `gender`             TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,
  `hairStyle`          TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,
  `hairColor`          TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,
  `wig`                TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,
  `face`               TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,
  `job`                TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,
  `mapID`              INT UNSIGNED        NOT NULL DEFAULT 0,
  `lv`                 TINYINT(3) UNSIGNED NOT NULL DEFAULT 1,
  `jlv1`               TINYINT(3) UNSIGNED NOT NULL DEFAULT 1,
  `jlv2x`              TINYINT(3) UNSIGNED NOT NULL DEFAULT 1,
  `jlv2t`              TINYINT(3) UNSIGNED NOT NULL DEFAULT 1,
  `dominionlv`         TINYINT(3) UNSIGNED NOT NULL DEFAULT 1,
  `dominionjlv`        TINYINT(3) UNSIGNED NOT NULL DEFAULT 1,
  `jointjlv`           TINYINT(3) UNSIGNED NOT NULL DEFAULT 1,
  `dreserve`           TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,       -- (byte)==1
  `questRemaining`     SMALLINT UNSIGNED   NOT NULL DEFAULT 3,       -- (ushort)
  `questresettime`     DATETIME            NOT NULL DEFAULT '2000-01-01 00:00:00',
  `fame`               INT UNSIGNED        NOT NULL DEFAULT 0,
  `slot`               TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,
  `x`                  TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,
  `y`                  TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,
  `dir`                TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,
  `save_map`           INT UNSIGNED        NOT NULL DEFAULT 0,
  `save_x`             TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,
  `save_y`             TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,
  `hp`                 INT UNSIGNED        NOT NULL DEFAULT 0,
  `max_hp`             INT UNSIGNED        NOT NULL DEFAULT 0,
  `mp`                 INT UNSIGNED        NOT NULL DEFAULT 0,
  `max_mp`             INT UNSIGNED        NOT NULL DEFAULT 0,
  `sp`                 INT UNSIGNED        NOT NULL DEFAULT 0,
  `max_sp`             INT UNSIGNED        NOT NULL DEFAULT 0,
  `ep`                 INT UNSIGNED        NOT NULL DEFAULT 0,
  `eplogindate`        DATETIME            NOT NULL DEFAULT '2000-01-01 00:00:00',
  `epgreetingdate`     DATETIME            NOT NULL DEFAULT '2000-01-01 00:00:00',
  `epused`             SMALLINT            NOT NULL DEFAULT 0,       -- (short)
  `depused`            SMALLINT            NOT NULL DEFAULT 0,       -- (short)
  `cl`                 SMALLINT            NOT NULL DEFAULT 0,       -- (short)
  `dcl`                SMALLINT            NOT NULL DEFAULT 0,       -- (short)
  `str`                SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `dex`                SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `intel`              SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `vit`                SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `agi`                SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `mag`                SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `dstr`               SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `ddex`               SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `dintel`             SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `dvit`               SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `dagi`               SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `dmag`               SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `statspoint`         SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `dstatpoint`         SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `skillpoint`         SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `skillpoint2x`       SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `skillpoint2t`       SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `gold`               INT                 NOT NULL DEFAULT 0,       -- (int)
  `cp`                 INT UNSIGNED        NOT NULL DEFAULT 0,
  `ecoin`              INT UNSIGNED        NOT NULL DEFAULT 0,
  `cexp`               INT UNSIGNED        NOT NULL DEFAULT 0,
  `jexp`               INT UNSIGNED        NOT NULL DEFAULT 0,
  `dcexp`              INT UNSIGNED        NOT NULL DEFAULT 0,
  `djexp`              INT UNSIGNED        NOT NULL DEFAULT 0,
  `jjexp`              INT UNSIGNED        NOT NULL DEFAULT 0,
  `wrp`                INT                 NOT NULL DEFAULT 0,       -- (int)
  `possession_target`  INT UNSIGNED        NOT NULL DEFAULT 0,
  `party`              INT UNSIGNED        NOT NULL DEFAULT 0,
  `ring`               INT UNSIGNED        NOT NULL DEFAULT 0,
  `golem`              INT UNSIGNED        NOT NULL DEFAULT 0,
  `stamp1`             SMALLINT            NOT NULL DEFAULT 0,       -- (int)(short)
  `stamp2`             SMALLINT            NOT NULL DEFAULT 0,
  `stamp3`             SMALLINT            NOT NULL DEFAULT 0,
  `stamp4`             SMALLINT            NOT NULL DEFAULT 0,
  `stamp5`             SMALLINT            NOT NULL DEFAULT 0,
  `stamp6`             SMALLINT            NOT NULL DEFAULT 0,
  `stamp7`             SMALLINT            NOT NULL DEFAULT 0,
  `stamp8`             SMALLINT            NOT NULL DEFAULT 0,
  `stamp9`             SMALLINT            NOT NULL DEFAULT 0,
  `stamp10`            SMALLINT            NOT NULL DEFAULT 0,
  `stamp11`            SMALLINT            NOT NULL DEFAULT 0,
  `questid`            INT UNSIGNED        NOT NULL DEFAULT 0,
  `questendtime`       DATETIME            NOT NULL DEFAULT '2000-01-01 00:00:00',
  `queststatus`        TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,
  `questcurrentcount1` INT                 NOT NULL DEFAULT 0,       -- (int)
  `questcurrentcount2` INT                 NOT NULL DEFAULT 0,
  `questcurrentcount3` INT                 NOT NULL DEFAULT 0,
  PRIMARY KEY (`char_id`),
  UNIQUE KEY `uk_char_name` (`name`),
  KEY `idx_char_account` (`account_id`),
  KEY `idx_char_wrp` (`wrp`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- inventory: INSERT on char creation, UPDATE ... WHERE char_id, SELECT * -> (byte[])data
CREATE TABLE IF NOT EXISTS `inventory` (
  `char_id` INT UNSIGNED NOT NULL,
  `data`    LONGBLOB     NULL,
  PRIMARY KEY (`char_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- warehouse: one row per account (count(*) check, UPDATE ... WHERE account_id)
CREATE TABLE IF NOT EXISTS `warehouse` (
  `account_id` INT UNSIGNED NOT NULL,
  `data`       LONGBLOB     NULL,
  PRIMARY KEY (`account_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- skill: REPLACE INTO `skill`(`char_id`,`skills`) -> (byte[])skills
CREATE TABLE IF NOT EXISTS `skill` (
  `char_id` INT UNSIGNED NOT NULL,
  `skills`  LONGBLOB     NULL,
  PRIMARY KEY (`char_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- cVar: REPLACE `cVar`(`char_id`,`values`) -> (byte[])values
CREATE TABLE IF NOT EXISTS `cVar` (
  `char_id` INT UNSIGNED NOT NULL,
  `values`  LONGBLOB     NULL,
  PRIMARY KEY (`char_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- aVar: REPLACE INTO `aVar`(`account_id`,`values`) -> (byte[])values
CREATE TABLE IF NOT EXISTS `aVar` (
  `account_id` INT UNSIGNED NOT NULL,
  `values`     LONGBLOB     NULL,
  PRIMARY KEY (`account_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- sVar: TRUNCATE + INSERT(`name`,`type`,`content`); read (byte)type, (string)name, (string)content
CREATE TABLE IF NOT EXISTS `sVar` (
  `name`    VARCHAR(128)        NOT NULL,
  `type`    TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,   -- 0=string 1=int 2=mask
  `content` TEXT                NULL,
  PRIMARY KEY (`type`, `name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- npcstates: REPLACE INTO `npcstates`(`char_id`,`data`) -> (byte[])data
CREATE TABLE IF NOT EXISTS `npcstates` (
  `char_id` INT UNSIGNED NOT NULL,
  `data`    LONGBLOB     NULL,
  PRIMARY KEY (`char_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- friend: (uint)char_id, (uint)friend_char_id
CREATE TABLE IF NOT EXISTS `friend` (
  `char_id`        INT UNSIGNED NOT NULL,
  `friend_char_id` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`char_id`, `friend_char_id`),
  KEY `idx_friend_friend` (`friend_char_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- party: NewParty uses LAST_INSERT_ID -> party_id auto-increment; leader/member1..8 (uint)
CREATE TABLE IF NOT EXISTS `party` (
  `party_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `leader`   INT UNSIGNED NOT NULL DEFAULT 0,
  `name`     VARCHAR(64)  NOT NULL DEFAULT '',
  `member1`  INT UNSIGNED NOT NULL DEFAULT 0,
  `member2`  INT UNSIGNED NOT NULL DEFAULT 0,
  `member3`  INT UNSIGNED NOT NULL DEFAULT 0,
  `member4`  INT UNSIGNED NOT NULL DEFAULT 0,
  `member5`  INT UNSIGNED NOT NULL DEFAULT 0,
  `member6`  INT UNSIGNED NOT NULL DEFAULT 0,
  `member7`  INT UNSIGNED NOT NULL DEFAULT 0,
  `member8`  INT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (`party_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- ring (guild): NewRing uses LAST_INSERT_ID; emblem may be NULL (code checks DBNull)
CREATE TABLE IF NOT EXISTS `ring` (
  `ring_id`     INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `leader`      INT UNSIGNED NOT NULL DEFAULT 0,
  `name`        VARCHAR(64)  NOT NULL DEFAULT '',
  `fame`        INT UNSIGNED NOT NULL DEFAULT 0,
  `emblem`      MEDIUMBLOB   NULL DEFAULT NULL,
  `emblem_date` DATETIME     NOT NULL DEFAULT '2000-01-01 00:00:00',
  PRIMARY KEY (`ring_id`),
  KEY `idx_ring_name` (`name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- ringmember: (uint)char_id, (int)(uint)right
CREATE TABLE IF NOT EXISTS `ringmember` (
  `ring_id` INT UNSIGNED NOT NULL,
  `char_id` INT UNSIGNED NOT NULL,
  `right`   INT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (`ring_id`, `char_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- bbs: SELECT * ... ORDER BY postdate; read name/title/content (string), postdate (DateTime)
CREATE TABLE IF NOT EXISTS `bbs` (
  `post_id`  INT UNSIGNED NOT NULL AUTO_INCREMENT,  -- not referenced by code; surrogate key
  `bbsid`    INT UNSIGNED NOT NULL DEFAULT 0,
  `postdate` DATETIME     NOT NULL DEFAULT '2000-01-01 00:00:00',
  `charid`   INT UNSIGNED NOT NULL DEFAULT 0,
  `name`     VARCHAR(64)  NOT NULL DEFAULT '',
  `title`    VARCHAR(255) NOT NULL DEFAULT '',
  `content`  TEXT         NULL,
  PRIMARY KEY (`post_id`),
  KEY `idx_bbs_board_date` (`bbsid`, `postdate`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- fgarden (flying garden): INSERT uses LAST_INSERT_ID -> fgarden_id auto-increment
CREATE TABLE IF NOT EXISTS `fgarden` (
  `fgarden_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `account_id` INT UNSIGNED NOT NULL DEFAULT 0,
  `part1`      INT UNSIGNED NOT NULL DEFAULT 0,
  `part2`      INT UNSIGNED NOT NULL DEFAULT 0,
  `part3`      INT UNSIGNED NOT NULL DEFAULT 0,
  `part4`      INT UNSIGNED NOT NULL DEFAULT 0,
  `part5`      INT UNSIGNED NOT NULL DEFAULT 0,
  `part6`      INT UNSIGNED NOT NULL DEFAULT 0,
  `part7`      INT UNSIGNED NOT NULL DEFAULT 0,
  `part8`      INT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (`fgarden_id`),
  UNIQUE KEY `uk_fgarden_account` (`account_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- fgarden_furniture: (byte)place, (uint)item_id/pict_id, (short)x/y/z, (ushort)dir/motion, (string)name
CREATE TABLE IF NOT EXISTS `fgarden_furniture` (
  `id`         INT UNSIGNED        NOT NULL AUTO_INCREMENT,  -- surrogate key, unused by code
  `fgarden_id` INT UNSIGNED        NOT NULL DEFAULT 0,
  `place`      TINYINT(3) UNSIGNED NOT NULL DEFAULT 0,
  `item_id`    INT UNSIGNED        NOT NULL DEFAULT 0,
  `pict_id`    INT UNSIGNED        NOT NULL DEFAULT 0,
  `x`          SMALLINT            NOT NULL DEFAULT 0,
  `y`          SMALLINT            NOT NULL DEFAULT 0,
  `z`          SMALLINT            NOT NULL DEFAULT 0,
  `dir`        SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `motion`     SMALLINT UNSIGNED   NOT NULL DEFAULT 0,
  `name`       VARCHAR(64)         NOT NULL DEFAULT '',
  PRIMARY KEY (`id`),
  KEY `idx_furniture_fgarden` (`fgarden_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- log: SagaLib Logger.SQLLog INSERT (eventType = enum name string); MapServer deletes rows > 3 days old
CREATE TABLE IF NOT EXISTS `log` (
  `log_id`    INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `eventType` VARCHAR(32)  NOT NULL DEFAULT '',
  `eventTime` DATETIME     NOT NULL DEFAULT '2000-01-01 00:00:00',
  `src`       VARCHAR(255) NOT NULL DEFAULT '',
  `dst`       VARCHAR(255) NOT NULL DEFAULT '',
  `detail`    TEXT         NULL,
  PRIMARY KEY (`log_id`),
  KEY `idx_log_time` (`eventTime`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- Test account: username test / password test (stored as MD5 hex of "test"), GM level 255 (highest level in GMCommand.csv).
-- INSERT INTO `login` (`username`,`password`,`deletepass`,`gmlevel`)
--   VALUES ('test', MD5('test'), MD5('test'), 255);
