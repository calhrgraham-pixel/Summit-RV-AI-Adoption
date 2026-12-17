-- =====================================================================
-- 01_setup.sql  |  Run this first, in a Snowsight SQL worksheet.
-- Creates a tiny warehouse, a database, two schemas, and the 3 empty
-- tables you'll load the CSVs into.
-- Tip: put your cursor in a statement and press Ctrl/Cmd+Enter to run it,
-- or use the dropdown next to Run and choose "Run All".
-- =====================================================================

USE ROLE ACCOUNTADMIN;   -- fine for a personal trial account

-- Smallest warehouse, shuts itself off after 60s idle so it barely uses credits
CREATE WAREHOUSE IF NOT EXISTS AI_WH
  WAREHOUSE_SIZE = 'XSMALL'
  AUTO_SUSPEND = 60
  AUTO_RESUME = TRUE
  INITIALLY_SUSPENDED = TRUE;

CREATE DATABASE IF NOT EXISTS AI_ADOPTION;
CREATE SCHEMA IF NOT EXISTS AI_ADOPTION.RAW;        -- data exactly as loaded
CREATE SCHEMA IF NOT EXISTS AI_ADOPTION.ANALYTICS;  -- your cleaned views + metrics

USE WAREHOUSE AI_WH;
USE SCHEMA AI_ADOPTION.RAW;

CREATE OR REPLACE TABLE EMPLOYEES (
  employee_id  VARCHAR,
  department   VARCHAR,
  location     VARCHAR,
  role         VARCHAR
);

CREATE OR REPLACE TABLE TOOL_EVENTS (
  event_id     VARCHAR,
  employee_id  VARCHAR,
  tool         VARCHAR,
  event_ts     TIMESTAMP_NTZ,
  use_case     VARCHAR
);

CREATE OR REPLACE TABLE AGENT_CONVERSATIONS (
  conversation_id VARCHAR,
  agent           VARCHAR,
  started_at      TIMESTAMP_NTZ,
  channel         VARCHAR,
  resolved        BOOLEAN,
  escalated       BOOLEAN,
  csat_score      NUMBER(1,0),
  handle_seconds  NUMBER,
  cost_usd        NUMBER(10,4)
);

-- After loading the CSVs (Step 4 of the tutorial), check the row counts:
-- SELECT 'employees' AS t, COUNT(*) FROM EMPLOYEES
-- UNION ALL SELECT 'tool_events', COUNT(*) FROM TOOL_EVENTS
-- UNION ALL SELECT 'agent_conversations', COUNT(*) FROM AGENT_CONVERSATIONS;
-- Expected: 390 / 12595 / 17483
