-- Owner: creates objects, used only by build.sh and migrations
CREATE USER IF NOT EXISTS 'pubquiz_owner'@'%' IDENTIFIED BY 'owner';
GRANT ALL PRIVILEGES ON pubquiz.* TO 'pubquiz_owner'@'%';

-- App: what both APIs use. EXECUTE only: no SELECT/INSERT on tables at all.
CREATE USER IF NOT EXISTS 'pubquiz_app'@'%' IDENTIFIED BY 'app';
GRANT EXECUTE ON pubquiz.* TO 'pubquiz_app'@'%';

-- Backup: read-only for mysqldump
CREATE USER IF NOT EXISTS 'pubquiz_backup'@'localhost' IDENTIFIED BY 'backup';
GRANT SELECT, SHOW VIEW, TRIGGER, LOCK TABLES, EVENT, PROCESS ON *.* TO 'pubquiz_backup'@'localhost';

FLUSH PRIVILEGES;
