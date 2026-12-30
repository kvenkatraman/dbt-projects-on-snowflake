-- =============================================================================
-- Tasty Bytes dbt Demo: Environment Setup & Source Data
-- Source: https://docs.snowflake.com/en/user-guide/tutorials/dbt-projects-on-snowflake-getting-started-tutorial
--
-- This script sets up the complete environment for the Tasty Bytes dbt project:
--   1. Warehouse for executing workspace actions
--   2. Database and schemas for integrations and model materializations
--   3. Logging, tracing, and metrics for observability
--   4. GitHub secret and API integration for connecting to your repository
--   5. Network rule and external access integration for dbt dependencies
--   6. Source data: Tasty Bytes foundational data model (raw zone tables + data load)
--
-- NOTE: Before running this script in a workspace, comment out any CREATE statements
-- for objects you already created during the "Set up your environment" steps:
--   CREATE OR REPLACE WAREHOUSE ...
--   CREATE OR REPLACE API INTEGRATION ...
--   CREATE OR REPLACE NETWORK RULE ...
--   CREATE OR REPLACE EXTERNAL ACCESS INTEGRATION ...
-- =============================================================================

USE ROLE ACCOUNTADMIN;

-- =============================================================================
-- STEP 1: Create a warehouse for executing workspace actions
-- A dedicated warehouse assigned to your workspace helps you log, trace,
-- and identify actions initiated from within that workspace.
-- The Tasty Bytes data model is fairly large, so an XL warehouse is recommended
-- for this one-time setup. Warehouses bill for the time they are running,
-- including idle time before auto-suspend, so this warehouse auto-suspends after
-- 60 seconds and is resized to SMALL at the end of this script.
-- Alternatively, you can use an existing warehouse in your account.
-- =============================================================================

CREATE WAREHOUSE tasty_bytes_dbt_wh WAREHOUSE_SIZE = XLARGE AUTO_SUSPEND = 60;

-- =============================================================================
-- STEP 2: Create a database and schemas for integrations and model materializations
-- The INTEGRATIONS schema stores objects Snowflake needs for GitHub integration.
-- The DEV and PROD schemas store materialized objects that your dbt project creates.
-- The RAW schema holds the Tasty Bytes foundational source data.
-- =============================================================================

CREATE DATABASE IF NOT EXISTS tasty_bytes_dbt_db;
-- Make Iceberg the default storage for this database: Iceberg tables (including dbt
-- models materialized as Iceberg) inherit the Snowflake catalog and external volume.
ALTER DATABASE tasty_bytes_dbt_db SET
  CATALOG = 'SNOWFLAKE'
  EXTERNAL_VOLUME = 'EXT_VOL_DATA_LAKE_ICEBERG';
CREATE SCHEMA IF NOT EXISTS tasty_bytes_dbt_db.dev;
CREATE SCHEMA IF NOT EXISTS tasty_bytes_dbt_db.prod;
-- Used for storing objects Snowflake needs for GitHub integration (secrets, etc.)
CREATE SCHEMA IF NOT EXISTS tasty_bytes_dbt_db.integrations;
-- Used for the Tasty Bytes foundational source data loaded from S3
CREATE SCHEMA IF NOT EXISTS tasty_bytes_dbt_db.raw;

-- =============================================================================
-- STEP 3: Enable logging, tracing, and metrics
-- You can capture logging and tracing events for a dbt project object and for
-- the task that runs it on a schedule. These settings must be applied to the
-- schemas where the dbt project object and task are deployed.
-- See: https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake-monitoring-observability
-- =============================================================================

ALTER SCHEMA tasty_bytes_dbt_db.dev SET LOG_LEVEL = 'INFO';
ALTER SCHEMA tasty_bytes_dbt_db.dev SET TRACE_LEVEL = 'ALWAYS';
ALTER SCHEMA tasty_bytes_dbt_db.dev SET METRIC_LEVEL = 'ALL';

ALTER SCHEMA tasty_bytes_dbt_db.prod SET LOG_LEVEL = 'INFO';
ALTER SCHEMA tasty_bytes_dbt_db.prod SET TRACE_LEVEL = 'ALWAYS';
ALTER SCHEMA tasty_bytes_dbt_db.prod SET METRIC_LEVEL = 'ALL';

-- =============================================================================
-- STEP 4: Create a GitHub secret and API integration
-- Moved to git_integration_setup.sql (reads credentials from environment variables).
-- Run it after this script: snow sql -f tasty_bytes_dbt_demo/setup/git_integration_setup.sql
-- =============================================================================

-- =============================================================================
-- STEP 5: (Optional) Create a network rule and external access integration
-- If you plan to run 'dbt deps' in a workspace, dbt will need to access remote
-- URLs to download dependencies (e.g. packages from the dbt Package Hub or
-- from GitHub). Most dbt projects specify dependencies in their packages.yml
-- file, which must be installed in the workspace before other commands will work.
-- See: https://docs.snowflake.com/en/developer-guide/external-network-access/creating-using-external-network-access
-- =============================================================================

USE tasty_bytes_dbt_db.integrations;

-- Create NETWORK RULE for external access integration
CREATE OR REPLACE NETWORK RULE dbt_network_rule
  MODE = EGRESS
  TYPE = HOST_PORT
  -- Minimal URL allowlist that is required for dbt deps
  VALUE_LIST = (
    'hub.getdbt.com',
    'codeload.github.com'
    );

-- Create EXTERNAL ACCESS INTEGRATION for dbt access to external dbt package locations
CREATE OR REPLACE EXTERNAL ACCESS INTEGRATION dbt_ext_access
  ALLOWED_NETWORK_RULES = (dbt_network_rule)
  ENABLED = TRUE;

-- =============================================================================
-- STEP 6: Set up source data - Tasty Bytes foundational data model
-- The dbt project uses the foundational data model for the fictitious Tasty Bytes
-- food truck brand as its source data for transformations.
-- This section creates a file format and external stage pointing to S3, builds
-- the raw zone tables, and loads data into them.
-- =============================================================================

-- File format and external stage

CREATE OR REPLACE FILE FORMAT tasty_bytes_dbt_db.public.csv_ff 
type = 'csv';

CREATE OR REPLACE STAGE tasty_bytes_dbt_db.public.s3load
COMMENT = 'Quickstarts S3 Stage Connection'
url = 's3://sfquickstarts/frostbyte_tastybytes/'
file_format = tasty_bytes_dbt_db.public.csv_ff;

-- =============================================================================
--  Raw zone table builds (Snowflake-managed Iceberg tables)
--  Iceberg type rules: VARCHAR(n) -> STRING, TIME/TIMESTAMP max scale 6,
--  VARIANT requires ICEBERG_VERSION = 3.
-- =============================================================================

-- country table build
-- Drop first: CREATE OR REPLACE ICEBERG TABLE can't replace an existing standard table
DROP TABLE IF EXISTS tasty_bytes_dbt_db.raw.country;
CREATE OR REPLACE ICEBERG TABLE tasty_bytes_dbt_db.raw.country
(
    country_id NUMBER(18,0),
    country STRING,
    iso_currency STRING,
    iso_country STRING,
    city_id NUMBER(19,0),
    city STRING,
    city_population STRING
)
CATALOG = 'SNOWFLAKE'
EXTERNAL_VOLUME = 'EXT_VOL_DATA_LAKE_ICEBERG'
COMMENT = '{"origin":"sf_sit-is", "name":"tasty-bytes-dbt", "version":{"major":1, "minor":0}, "attributes":{"is_quickstart":1, "source":"sql"}}';

-- franchise table build
-- Drop first: CREATE OR REPLACE ICEBERG TABLE can't replace an existing standard table
DROP TABLE IF EXISTS tasty_bytes_dbt_db.raw.franchise;
CREATE OR REPLACE ICEBERG TABLE tasty_bytes_dbt_db.raw.franchise 
(
    franchise_id NUMBER(38,0),
    first_name STRING,
    last_name STRING,
    city STRING,
    country STRING,
    e_mail STRING,
    phone_number STRING 
)
CATALOG = 'SNOWFLAKE'
EXTERNAL_VOLUME = 'EXT_VOL_DATA_LAKE_ICEBERG'
COMMENT = '{"origin":"sf_sit-is", "name":"tasty-bytes-dbt", "version":{"major":1, "minor":0}, "attributes":{"is_quickstart":1, "source":"sql"}}';

-- location table build
-- Drop first: CREATE OR REPLACE ICEBERG TABLE can't replace an existing standard table
DROP TABLE IF EXISTS tasty_bytes_dbt_db.raw.location;
CREATE OR REPLACE ICEBERG TABLE tasty_bytes_dbt_db.raw.location
(
    location_id NUMBER(19,0),
    placekey STRING,
    location STRING,
    city STRING,
    region STRING,
    iso_country_code STRING,
    country STRING
)
CATALOG = 'SNOWFLAKE'
EXTERNAL_VOLUME = 'EXT_VOL_DATA_LAKE_ICEBERG'
COMMENT = '{"origin":"sf_sit-is", "name":"tasty-bytes-dbt", "version":{"major":1, "minor":0}, "attributes":{"is_quickstart":1, "source":"sql"}}';

-- menu table build
-- Drop first: CREATE OR REPLACE ICEBERG TABLE can't replace an existing standard table
DROP TABLE IF EXISTS tasty_bytes_dbt_db.raw.menu;
CREATE OR REPLACE ICEBERG TABLE tasty_bytes_dbt_db.raw.menu
(
    menu_id NUMBER(19,0),
    menu_type_id NUMBER(38,0),
    menu_type STRING,
    truck_brand_name STRING,
    menu_item_id NUMBER(38,0),
    menu_item_name STRING,
    item_category STRING,
    item_subcategory STRING,
    cost_of_goods_usd NUMBER(38,4),
    sale_price_usd NUMBER(38,4),
    menu_item_health_metrics_obj VARIANT
)
CATALOG = 'SNOWFLAKE'
EXTERNAL_VOLUME = 'EXT_VOL_DATA_LAKE_ICEBERG'
ICEBERG_VERSION = 3
COMMENT = '{"origin":"sf_sit-is", "name":"tasty-bytes-dbt", "version":{"major":1, "minor":0}, "attributes":{"is_quickstart":1, "source":"sql"}}';

-- truck table build
-- Drop first: CREATE OR REPLACE ICEBERG TABLE can't replace an existing standard table
DROP TABLE IF EXISTS tasty_bytes_dbt_db.raw.truck;
CREATE OR REPLACE ICEBERG TABLE tasty_bytes_dbt_db.raw.truck
(
    truck_id NUMBER(38,0),
    menu_type_id NUMBER(38,0),
    primary_city STRING,
    region STRING,
    iso_region STRING,
    country STRING,
    iso_country_code STRING,
    franchise_flag NUMBER(38,0),
    year NUMBER(38,0),
    make STRING,
    model STRING,
    ev_flag NUMBER(38,0),
    franchise_id NUMBER(38,0),
    truck_opening_date DATE
)
CATALOG = 'SNOWFLAKE'
EXTERNAL_VOLUME = 'EXT_VOL_DATA_LAKE_ICEBERG'
COMMENT = '{"origin":"sf_sit-is", "name":"tasty-bytes-dbt", "version":{"major":1, "minor":0}, "attributes":{"is_quickstart":1, "source":"sql"}}';

-- order_header table build
-- Drop first: CREATE OR REPLACE ICEBERG TABLE can't replace an existing standard table
DROP TABLE IF EXISTS tasty_bytes_dbt_db.raw.order_header;
CREATE OR REPLACE ICEBERG TABLE tasty_bytes_dbt_db.raw.order_header
(
    order_id NUMBER(38,0),
    truck_id NUMBER(38,0),
    location_id FLOAT,
    customer_id NUMBER(38,0),
    discount_id STRING,
    shift_id NUMBER(38,0),
    shift_start_time TIME(6),
    shift_end_time TIME(6),
    order_channel STRING,
    order_ts TIMESTAMP_NTZ(6),
    served_ts STRING,
    order_currency STRING,
    order_amount NUMBER(38,4),
    order_tax_amount STRING,
    order_discount_amount STRING,
    order_total NUMBER(38,4)
)
CATALOG = 'SNOWFLAKE'
EXTERNAL_VOLUME = 'EXT_VOL_DATA_LAKE_ICEBERG'
COMMENT = '{"origin":"sf_sit-is", "name":"tasty-bytes-dbt", "version":{"major":1, "minor":0}, "attributes":{"is_quickstart":1, "source":"sql"}}';

-- order_detail table build
-- Drop first: CREATE OR REPLACE ICEBERG TABLE can't replace an existing standard table
DROP TABLE IF EXISTS tasty_bytes_dbt_db.raw.order_detail;
CREATE OR REPLACE ICEBERG TABLE tasty_bytes_dbt_db.raw.order_detail 
(
    order_detail_id NUMBER(38,0),
    order_id NUMBER(38,0),
    menu_item_id NUMBER(38,0),
    discount_id STRING,
    line_number NUMBER(38,0),
    quantity NUMBER(5,0),
    unit_price NUMBER(38,4),
    price NUMBER(38,4),
    order_item_discount_amount STRING
)
CATALOG = 'SNOWFLAKE'
EXTERNAL_VOLUME = 'EXT_VOL_DATA_LAKE_ICEBERG'
COMMENT = '{"origin":"sf_sit-is", "name":"tasty-bytes-dbt", "version":{"major":1, "minor":0}, "attributes":{"is_quickstart":1, "source":"sql"}}';

-- customer_loyalty table build
-- Drop first: CREATE OR REPLACE ICEBERG TABLE can't replace an existing standard table
DROP TABLE IF EXISTS tasty_bytes_dbt_db.raw.customer_loyalty;
CREATE OR REPLACE ICEBERG TABLE tasty_bytes_dbt_db.raw.customer_loyalty
(
    customer_id NUMBER(38,0),
    first_name STRING,
    last_name STRING,
    city STRING,
    country STRING,
    postal_code STRING,
    preferred_language STRING,
    gender STRING,
    favourite_brand STRING,
    marital_status STRING,
    children_count STRING,
    sign_up_date DATE,
    birthday_date DATE,
    e_mail STRING,
    phone_number STRING
)
CATALOG = 'SNOWFLAKE'
EXTERNAL_VOLUME = 'EXT_VOL_DATA_LAKE_ICEBERG'
COMMENT = '{"origin":"sf_sit-is", "name":"tasty-bytes-dbt", "version":{"major":1, "minor":0}, "attributes":{"is_quickstart":1, "source":"sql"}}';

-- =============================================================================
--  Raw zone data loads from S3 stage
-- =============================================================================

-- country table load
COPY INTO tasty_bytes_dbt_db.raw.country
FROM @tasty_bytes_dbt_db.public.s3load/raw_pos/country/;

-- franchise table load
COPY INTO tasty_bytes_dbt_db.raw.franchise
FROM @tasty_bytes_dbt_db.public.s3load/raw_pos/franchise/;

-- location table load
COPY INTO tasty_bytes_dbt_db.raw.location
FROM @tasty_bytes_dbt_db.public.s3load/raw_pos/location/;

-- menu table load
COPY INTO tasty_bytes_dbt_db.raw.menu
FROM @tasty_bytes_dbt_db.public.s3load/raw_pos/menu/;

-- truck table load
COPY INTO tasty_bytes_dbt_db.raw.truck
FROM @tasty_bytes_dbt_db.public.s3load/raw_pos/truck/;

-- customer_loyalty table load
COPY INTO tasty_bytes_dbt_db.raw.customer_loyalty
FROM @tasty_bytes_dbt_db.public.s3load/raw_customer/customer_loyalty/;

-- order_header table load
COPY INTO tasty_bytes_dbt_db.raw.order_header
FROM @tasty_bytes_dbt_db.public.s3load/raw_pos/order_header/;

-- order_detail table load
COPY INTO tasty_bytes_dbt_db.raw.order_detail
FROM @tasty_bytes_dbt_db.public.s3load/raw_pos/order_detail/;

-- =============================================================================
-- Resize the warehouse now that the source data is built
-- SMALL is sufficient for compiling, running, and scheduling the dbt project.
-- =============================================================================

ALTER WAREHOUSE tasty_bytes_dbt_wh SET WAREHOUSE_SIZE = SMALL;

-- =============================================================================
-- Setup complete
-- =============================================================================

SELECT 'tasty_bytes_dbt_db setup is now complete' AS note;
