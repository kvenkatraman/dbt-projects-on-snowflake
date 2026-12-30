-- =============================================================================
-- GitHub credentials and API integration for dbt Projects on Snowflake
-- Split out of tasty_bytes_setup.sql so credentials stay out of the main setup script.
-- Prerequisite: run tasty_bytes_setup.sql first (creates tasty_bytes_dbt_db.integrations).
-- Requires GH_PERSONAL_USERNAME, GH_PERSONAL_PAT and GH_PERSONAL_ACCOUNT_URL environment variables; run with:
--   snow sql -f tasty_bytes_dbt_demo/setup/git_integration_setup.sql
-- =============================================================================

USE ROLE ACCOUNTADMIN;

-- =============================================================================
-- STEP 4: Create a GitHub secret and API integration
-- Snowflake needs an API integration to interact with GitHub.
-- If your repository is private, you must also create a secret to store GitHub
-- credentials. You then reference the secret in the API integration definition
-- and when creating the workspace for your dbt project.
--
-- Creating a secret requires a personal access token for your repository.
-- See: https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens
--
-- Alternatively, your admin can set up one OAuth2 integration for the team instead of managing personal access tokens.
-- See: https://docs.snowflake.com/en/user-guide/ui-snowsight/workspaces-git
-- =============================================================================

-- Credentials are read from the GH_PERSONAL_USERNAME / GH_PERSONAL_PAT OS environment
-- variables. Run this script with Snowflake CLI so they get substituted:
--   snow sql -f tasty_bytes_dbt_demo/setup/git_integration_setup.sql
USE tasty_bytes_dbt_db.integrations;
CREATE OR REPLACE SECRET tasty_bytes_dbt_db.integrations.tb_dbt_git_secret
  TYPE = password
  USERNAME = '<% ctx.env.GH_PERSONAL_USERNAME %>'
  PASSWORD = '<% ctx.env.GH_PERSONAL_PAT %>';

-- GH_PERSONAL_ACCOUNT_URL holds the URL of the GitHub account for your forked
-- repository, e.g. https://github.com/my-github-account
-- This API integration is used when creating a workspace in Snowsight (Projects > Workspaces)
-- to connect Snowflake to your forked GitHub repository.
CREATE OR REPLACE API INTEGRATION tb_dbt_git_api_integration
  API_PROVIDER = git_https_api
  API_ALLOWED_PREFIXES = ('<% ctx.env.GH_PERSONAL_ACCOUNT_URL %>')
  -- Comment out the following line if your forked repository is public
  ALLOWED_AUTHENTICATION_SECRETS = (tasty_bytes_dbt_db.integrations.tb_dbt_git_secret)
  ENABLED = TRUE;
