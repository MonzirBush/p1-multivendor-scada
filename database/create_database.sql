-- P1 multi-vendor SCADA: MariaDB setup
-- Run once as an administrator, for example in HeidiSQL.
-- Replace 'change-me' with your own password before running, and never commit it.

CREATE DATABASE IF NOT EXISTS p1_scada CHARACTER SET utf8mb4;

CREATE USER IF NOT EXISTS 'ignition'@'localhost' IDENTIFIED BY 'change-me';

-- Rights on this one database only. Ignition needs CREATE, ALTER, INDEX and DROP
-- because it builds and maintains its own history and alarm journal tables.
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX, DROP
    ON p1_scada.* TO 'ignition'@'localhost';

-- No tables are created here. Ignition creates them on first use:
--   history:       sqlth_* and sqlt_data_1_<year>_<month>
--   alarm journal: alarm_events and alarm_event_data
