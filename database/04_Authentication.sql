IF OBJECT_ID('dbo.DownWorkCredential','U') IS NULL
CREATE TABLE dbo.DownWorkCredential(
 user_id int PRIMARY KEY REFERENCES dbo.[User](user_id),
 salt varbinary(32) NOT NULL,
 digest varbinary(64) NOT NULL
);
