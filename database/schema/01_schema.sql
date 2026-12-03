-- =====================================================================
--  PubQuiz — physical data model (MySQL 8.0)
--  Naming follows "LAM 23-24 Naming Conventions for Database Modeling":
--    tables          UpperCamelCase, singular        (Question, AnswerOption)
--    association     the association verb             (includes)
--    columns         lowerCamelCase                   (displayName)
--    primary key     pk_<field> / pk_<table>          (pk_question)
--    foreign key     fk_<referredTable>_<verb>        (fk_organiser_writes)
--    PK + FK         pkfk_<referredTable>             (pkfk_event)
--    FK constraint   fkc_<Source>_<verb>_<Target>     (fkc_Question_writes_Organiser)
--    index           idx_<type>_<field(s)>            (idx_unique_email)
--  Not covered by the convention (own choice, applied consistently):
--    CHECK constraint  ck_<Table>_<field>             (ck_Question_timeLimitSec)
--    normal index type written as "btree"             (idx_btree_occurredAt)
--    every FK column gets an explicit idx_ index; otherwise MySQL adds its
--    own index named after the fkc_ constraint
--  Table names are case-sensitive on Linux: keep exactly this spelling in SQL.
-- =====================================================================
SET NAMES utf8mb4;
SET time_zone = '+00:00';

DROP DATABASE IF EXISTS pubquiz;
CREATE DATABASE pubquiz CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE pubquiz;

-- ---------------------------------------------------------------------
-- Organiser : person who writes questions and runs events
-- ---------------------------------------------------------------------
CREATE TABLE Organiser (
  pk_organiser   INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  email          VARCHAR(254) NOT NULL,
  passwordHash   CHAR(60)     NOT NULL,          -- bcrypt, hashed in the API
  displayName    VARCHAR(60)  NOT NULL,
  createdAt      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT idx_unique_email   UNIQUE (email),
  CONSTRAINT ck_Organiser_email CHECK (email LIKE '%_@_%._%')
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Category : topic of a question (Category classifies Question)
-- ---------------------------------------------------------------------
CREATE TABLE Category (
  pk_category  INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  name         VARCHAR(60) NOT NULL,
  CONSTRAINT idx_unique_name UNIQUE (name)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Question  (Organiser writes Question, Category classifies Question)
-- ---------------------------------------------------------------------
CREATE TABLE Question (
  pk_question             INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  fk_organiser_writes     INT UNSIGNED NOT NULL,
  fk_category_classifies  INT UNSIGNED NULL,
  text                    VARCHAR(500) NOT NULL,
  timeLimitSec            SMALLINT UNSIGNED NOT NULL DEFAULT 30,
  points                  TINYINT UNSIGNED  NOT NULL DEFAULT 10,
  isArchived              BOOLEAN NOT NULL DEFAULT FALSE,
  createdAt               DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updatedAt               DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  CONSTRAINT fkc_Question_writes_Organiser FOREIGN KEY (fk_organiser_writes)
    REFERENCES Organiser(pk_organiser) ON DELETE RESTRICT,
  CONSTRAINT fkc_Question_classifies_Category FOREIGN KEY (fk_category_classifies)
    REFERENCES Category(pk_category) ON DELETE SET NULL,
  CONSTRAINT ck_Question_timeLimitSec CHECK (timeLimitSec BETWEEN 5 AND 300),
  CONSTRAINT ck_Question_text         CHECK (CHAR_LENGTH(TRIM(text)) >= 5),
  INDEX idx_btree_fk_organiser_writes    (fk_organiser_writes),
  INDEX idx_btree_fk_category_classifies (fk_category_classifies)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- AnswerOption  (Question offers AnswerOption)
-- ---------------------------------------------------------------------
CREATE TABLE AnswerOption (
  pk_answerOption     INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  fk_question_offers  INT UNSIGNED NOT NULL,
  text                VARCHAR(200) NOT NULL,
  isCorrect           BOOLEAN NOT NULL DEFAULT FALSE,
  position            TINYINT UNSIGNED NOT NULL,
  CONSTRAINT fkc_AnswerOption_offers_Question FOREIGN KEY (fk_question_offers)
    REFERENCES Question(pk_question) ON DELETE CASCADE,
  CONSTRAINT idx_unique_fk_question_offers_position UNIQUE (fk_question_offers, position),
  CONSTRAINT ck_AnswerOption_position CHECK (position BETWEEN 1 AND 6)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Event  (Organiser organises Event)
-- ---------------------------------------------------------------------
CREATE TABLE Event (
  pk_event               INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  fk_organiser_organises INT UNSIGNED NOT NULL,
  title                  VARCHAR(120) NOT NULL,
  venue                  VARCHAR(120) NOT NULL,
  scheduledAt            DATETIME(3)  NOT NULL,
  status                 ENUM('DRAFT','READY','DONE') NOT NULL DEFAULT 'DRAFT',
  createdAt              DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fkc_Event_organises_Organiser FOREIGN KEY (fk_organiser_organises)
    REFERENCES Organiser(pk_organiser) ON DELETE RESTRICT,
  INDEX idx_btree_fk_organiser_organises (fk_organiser_organises)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- includes : association class "Event includes Question"
--   (association table: named after the verb, keys without the verb)
-- ---------------------------------------------------------------------
CREATE TABLE includes (
  pkfk_event         INT UNSIGNED NOT NULL,
  pkfk_question      INT UNSIGNED NOT NULL,
  position           SMALLINT UNSIGNED NOT NULL,
  timeLimitOverride  SMALLINT UNSIGNED NULL,
  PRIMARY KEY (pkfk_event, pkfk_question),
  CONSTRAINT idx_unique_pkfk_event_position UNIQUE (pkfk_event, position),
  CONSTRAINT fkc_includes_Event    FOREIGN KEY (pkfk_event)    REFERENCES Event(pk_event)       ON DELETE CASCADE,
  CONSTRAINT fkc_includes_Question FOREIGN KEY (pkfk_question) REFERENCES Question(pk_question) ON DELETE RESTRICT,
  CONSTRAINT ck_includes_timeLimitOverride CHECK (timeLimitOverride IS NULL OR timeLimitOverride BETWEEN 5 AND 300),
  INDEX idx_btree_pkfk_question (pkfk_question)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- QuizSession : one live run of an event  (Event hosts QuizSession)
-- ---------------------------------------------------------------------
CREATE TABLE QuizSession (
  pk_quizSession     INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  fk_event_hosts     INT UNSIGNED NOT NULL,
  code               CHAR(6) NOT NULL,
  status             ENUM('WAITING','IN_PROGRESS','COMPLETED') NOT NULL DEFAULT 'WAITING',
  phase              ENUM('NONE','OPEN','CLOSED') NOT NULL DEFAULT 'NONE',
  currentPosition    SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  questionOpenedAt   DATETIME(3) NULL,
  questionClosesAt   DATETIME(3) NULL,
  isLocked           BOOLEAN NOT NULL DEFAULT FALSE,   -- no more joins
  version            INT UNSIGNED NOT NULL DEFAULT 1,  -- bumped on every change, clients poll it
  createdAt          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  startedAt          DATETIME(3) NULL,
  finishedAt         DATETIME(3) NULL,
  CONSTRAINT idx_unique_code UNIQUE (code),
  CONSTRAINT fkc_QuizSession_hosts_Event FOREIGN KEY (fk_event_hosts)
    REFERENCES Event(pk_event) ON DELETE RESTRICT,
  INDEX idx_btree_fk_event_hosts (fk_event_hosts)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Participant  (Participant joins QuizSession)
-- ---------------------------------------------------------------------
CREATE TABLE Participant (
  pk_participant       INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  fk_quizSession_joins INT UNSIGNED NOT NULL,
  pseudonym            VARCHAR(30) NOT NULL,
  teamName             VARCHAR(40) NULL,
  isRemoved            BOOLEAN NOT NULL DEFAULT FALSE,
  finalScore           INT UNSIGNED NULL,
  finalRank            SMALLINT UNSIGNED NULL,
  joinedAt             DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT idx_unique_fk_quizSession_joins_pseudonym UNIQUE (fk_quizSession_joins, pseudonym),
  CONSTRAINT fkc_Participant_joins_QuizSession FOREIGN KEY (fk_quizSession_joins)
    REFERENCES QuizSession(pk_quizSession) ON DELETE CASCADE,
  CONSTRAINT ck_Participant_pseudonym CHECK (CHAR_LENGTH(TRIM(pseudonym)) BETWEEN 2 AND 30)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Submission : one answer given by a participant
--   Participant submits Submission, Submission answers Question,
--   Submission selects AnswerOption, Submission isMadeIn QuizSession
-- ---------------------------------------------------------------------
CREATE TABLE Submission (
  pk_submission              BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  fk_quizSession_isMadeIn    INT UNSIGNED NOT NULL,
  fk_participant_submits     INT UNSIGNED NOT NULL,
  fk_question_answers        INT UNSIGNED NOT NULL,
  fk_answerOption_selects    INT UNSIGNED NOT NULL,
  isCorrect                  BOOLEAN NOT NULL,
  pointsAwarded              SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  submittedAt                DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT idx_unique_fk_participant_submits_fk_question_answers
    UNIQUE (fk_participant_submits, fk_question_answers),          -- one answer per question
  CONSTRAINT fkc_Submission_isMadeIn_QuizSession FOREIGN KEY (fk_quizSession_isMadeIn)
    REFERENCES QuizSession(pk_quizSession) ON DELETE CASCADE,
  CONSTRAINT fkc_Submission_submits_Participant FOREIGN KEY (fk_participant_submits)
    REFERENCES Participant(pk_participant) ON DELETE CASCADE,
  CONSTRAINT fkc_Submission_answers_Question FOREIGN KEY (fk_question_answers)
    REFERENCES Question(pk_question),
  CONSTRAINT fkc_Submission_selects_AnswerOption FOREIGN KEY (fk_answerOption_selects)
    REFERENCES AnswerOption(pk_answerOption),
  INDEX idx_btree_fk_quizSession_isMadeIn_fk_question_answers (fk_quizSession_isMadeIn, fk_question_answers),
  INDEX idx_btree_fk_question_answers     (fk_question_answers),
  INDEX idx_btree_fk_answerOption_selects (fk_answerOption_selects)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- JsonSchema : JSON schemas used to validate API payloads
-- ---------------------------------------------------------------------
CREATE TABLE JsonSchema (
  pk_name     VARCHAR(60) PRIMARY KEY,
  schemaJson  JSON NOT NULL
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- AuditLog : who did what (actorId / entityId are not foreign keys,
-- they point to different tables depending on actorType / entity)
-- ---------------------------------------------------------------------
CREATE TABLE AuditLog (
  pk_auditLog  BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  occurredAt   DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  actorType    ENUM('organiser','participant','system') NOT NULL,
  actorId      INT UNSIGNED NULL,
  action       VARCHAR(60) NOT NULL,
  entity       VARCHAR(40) NOT NULL,
  entityId     INT UNSIGNED NULL,
  success      BOOLEAN NOT NULL DEFAULT TRUE,
  details      JSON NULL,
  INDEX idx_btree_entity_entityId (entity, entityId),
  INDEX idx_btree_occurredAt (occurredAt)
) ENGINE=InnoDB;
