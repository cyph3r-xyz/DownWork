-- DownWork runtime SQL. Run selected batches in a fresh SSMS window with no open transactions.
-- Change parameter defaults to match the selected record. Business rules may reject unmatched IDs.
-- Writes roll back. SQL Server can still advance identity counters. Never run against production.
USE [FreelanceMarketplace]; SET QUOTED_IDENTIFIER ON; SET ANSI_NULLS ON; SET NOCOUNT ON;
GO

-- 001. System | Account
DECLARE @arg_uid int=1;
select u.user_id uid,display_name,email,city,country,bio,avatar_url,r.name role,f.freelancer_id fid,c.client_id cid,a.admin_id aid,
(select string_agg(p.perm_key,',') from Permission p join AdminRolePermission ar on ar.perm_id=p.perm_id where ar.role_id=a.role_id) permissions,
(select count(*) from Notification where user_id=u.user_id and read_at is null) unread,
w.available_bal balance,w.pending_bal pending
from [User] u join UserRole ur on ur.user_id=u.user_id join Role r on r.role_id=ur.role_id
left join FreelancerProfile f on f.user_id=u.user_id left join ClientProfile c on c.user_id=u.user_id
left join Admin a on a.user_id=u.user_id and a.status='Active' left join Wallet w on w.user_id=u.user_id
where u.user_id=@arg_uid and u.status='Active' and (r.name!='Administrator' or a.admin_id is not null)
GO

-- 002. System | Login
DECLARE @arg_email nvarchar(180)=N'example-test@example.invalid';
select u.user_id,salt,digest from [User] u join DownWorkCredential d on u.user_id=d.user_id where email=@arg_email
GO

-- 003. System | Demo
select u.user_id,display_name,r.name role from [User] u join UserRole ur on u.user_id=ur.user_id join Role r on ur.role_id=r.role_id where u.user_id in (1,41,161) and email in ('mariam.mansour1@example.com','dina.khalil41@example.com','dina.adel161@example.com') and not exists(select 1 from DownWorkCredential d where d.user_id=u.user_id) and status='Active'
GO

-- 004. System | Register
DECLARE @arg_name nvarchar(180)=N'Example';
DECLARE @arg_email nvarchar(180)=N'example-test@example.invalid';
DECLARE @arg_city nvarchar(180)=N'Example';
DECLARE @arg_country nvarchar(180)=N'Example';
DECLARE @arg_salt varbinary(64)=0x1234;
DECLARE @arg_digest varbinary(64)=0x1234;
DECLARE @arg_role nvarchar(180)=N'Client';
DECLARE @arg_headline nvarchar(180)=N'Example';
DECLARE @arg_rate decimal(18,2)=10.00;
DECLARE @arg_industry nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert [User](display_name,email,status,city,country,created_at) values(@arg_name,@arg_email,'Active',@arg_city,@arg_country,sysdatetime());
declare @new int=scope_identity();
insert DownWorkCredential(user_id,salt,digest) values(@new,@arg_salt,@arg_digest);
insert UserRole(user_id,role_id) select @new,role_id from Role where name=@arg_role;
if @arg_role='Freelancer' insert FreelancerProfile(user_id,headline,hourly_rate,experience_level,availability) values(@new,@arg_headline,@arg_rate,'Entry','Available');
else insert ClientProfile(user_id,industry) values(@new,@arg_industry);
insert Wallet(user_id,available_bal,pending_bal) values(@new,0,0);
select @new user_id;
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 005. System | Counts
select (select count(*) from Job where job_status='Open') jobs,(select count(*) from Service where listing_status='Published') services,(select count(*) from FreelancerProfile) talent
GO

-- 006. System | Categories
select category_id id,name from Category order by name
GO

-- 007. System | Skills
select skill_id id,name from Skill order by name
GO

-- 008. System | Languages
select language_id id,name from Language
GO

-- 009. System | My jobs
DECLARE @arg_cid int=1;
select job_id id,title name from Job where client_id=@arg_cid and job_status='Open'
GO

-- 010. System | My lists
DECLARE @arg_cid int=1;
select list_id id,name from TalentList where client_id=@arg_cid
GO

-- 011. System | Methods
DECLARE @arg_uid int=1;
select method_id id,type name from PaymentMethod where user_id=@arg_uid
GO

-- 012. Explore | Jobs
DECLARE @arg_fid int=41;
select j.*,c.user_id owner,u.display_name,u.country,k.name category,
(select string_agg(s.name,', ') from JobSkill js join Skill s on s.skill_id=js.skill_id where js.job_id=j.job_id) skills,
(select count(*) from Proposal where job_id=j.job_id) proposals,
(select count(*) from SavedJob where job_id=j.job_id and freelancer_id=@arg_fid) saved,
(select count(*) from Proposal where job_id=j.job_id and freelancer_id=@arg_fid) applied,
(select string_agg(file_url,' ') from JobAttachment where job_id=j.job_id) attachments
from Job j join ClientProfile c on j.client_id=c.client_id join [User] u on c.user_id=u.user_id join Category k on k.category_id=j.category_id where j.job_status='Open' and u.status='Active' order by posted_at desc,j.job_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 013. Work | Saved jobs
DECLARE @arg_fid int=41;
select j.*,c.user_id owner,u.display_name,u.country,k.name category,
(select string_agg(s.name,', ') from JobSkill js join Skill s on s.skill_id=js.skill_id where js.job_id=j.job_id) skills,
(select count(*) from Proposal where job_id=j.job_id) proposals,
(select count(*) from SavedJob where job_id=j.job_id and freelancer_id=@arg_fid) saved,
(select count(*) from Proposal where job_id=j.job_id and freelancer_id=@arg_fid) applied,
(select string_agg(file_url,' ') from JobAttachment where job_id=j.job_id) attachments
from Job j join ClientProfile c on j.client_id=c.client_id join [User] u on c.user_id=u.user_id join Category k on k.category_id=j.category_id where exists(select 1 from SavedJob where job_id=j.job_id and freelancer_id=@arg_fid) order by j.job_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 014. Work | My postings
DECLARE @arg_fid int=41;
DECLARE @arg_cid int=1;
select j.*,c.user_id owner,u.display_name,u.country,k.name category,
(select string_agg(s.name,', ') from JobSkill js join Skill s on s.skill_id=js.skill_id where js.job_id=j.job_id) skills,
(select count(*) from Proposal where job_id=j.job_id) proposals,
(select count(*) from SavedJob where job_id=j.job_id and freelancer_id=@arg_fid) saved,
(select count(*) from Proposal where job_id=j.job_id and freelancer_id=@arg_fid) applied,
(select string_agg(file_url,' ') from JobAttachment where job_id=j.job_id) attachments
from Job j join ClientProfile c on j.client_id=c.client_id join [User] u on c.user_id=u.user_id join Category k on k.category_id=j.category_id where j.client_id=@arg_cid order by job_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 015. Work | My postings/Post a job
DECLARE @arg_cid int=1;
DECLARE @arg_f_title nvarchar(180)=N'Example';
DECLARE @arg_f_category_id int=1;
DECLARE @arg_f_description nvarchar(180)=N'Example';
DECLARE @arg_f_budget decimal(18,2)=10.00;
DECLARE @arg_f_deadline date='20270201';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Job(client_id,title,category_id,description,budget,deadline,job_status,posted_at) values(@arg_cid,@arg_f_title,@arg_f_category_id,@arg_f_description,@arg_f_budget,@arg_f_deadline,'Open',sysdatetime())
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 016. Work | My postings/Edit job
DECLARE @arg_f_title nvarchar(180)=N'Example';
DECLARE @arg_f_category_id int=1;
DECLARE @arg_f_description nvarchar(180)=N'Example';
DECLARE @arg_f_budget decimal(18,2)=10.00;
DECLARE @arg_f_deadline date='20270201';
DECLARE @arg_job_id int=121;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Job set title=@arg_f_title,category_id=@arg_f_category_id,description=@arg_f_description,budget=@arg_f_budget,deadline=@arg_f_deadline where job_id=@arg_job_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 017. Work | My postings/Add skill
DECLARE @arg_job_id int=121;
DECLARE @arg_f_skill_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert JobSkill(job_id,skill_id) values(@arg_job_id,@arg_f_skill_id)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 018. Work | My postings/Close job
DECLARE @arg_job_id int=121;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Job set job_status='Closed' where job_id=@arg_job_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 019. Explore | Jobs/Save job
DECLARE @arg_job_id int=121;
DECLARE @arg_fid int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert SavedJob(job_id,freelancer_id) values(@arg_job_id,@arg_fid)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 020. Explore | Jobs/Unsave
DECLARE @arg_job_id int=121;
DECLARE @arg_fid int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete SavedJob where job_id=@arg_job_id and freelancer_id=@arg_fid
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 021. Explore | Jobs/Apply
DECLARE @arg_job_id int=121;
DECLARE @arg_fid int=41;
DECLARE @arg_f_cover_letter nvarchar(180)=N'Example';
DECLARE @arg_f_bid_amount decimal(18,2)=10.00;
DECLARE @arg_f_delivery_days int=1;
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Proposal(job_id,freelancer_id,proposal_status,cover_letter,bid_amount,delivery_days,submitted_at) values(@arg_job_id,@arg_fid,'Submitted',@arg_f_cover_letter,@arg_f_bid_amount,@arg_f_delivery_days,sysdatetime());insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'New proposal received.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 022. Work | Saved jobs/Unsave
DECLARE @arg_job_id int=121;
DECLARE @arg_fid int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete SavedJob where job_id=@arg_job_id and freelancer_id=@arg_fid
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 023. Work | Saved jobs/Apply
DECLARE @arg_job_id int=121;
DECLARE @arg_fid int=41;
DECLARE @arg_f_cover_letter nvarchar(180)=N'Example';
DECLARE @arg_f_bid_amount decimal(18,2)=10.00;
DECLARE @arg_f_delivery_days int=1;
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Proposal(job_id,freelancer_id,proposal_status,cover_letter,bid_amount,delivery_days,submitted_at) values(@arg_job_id,@arg_fid,'Submitted',@arg_f_cover_letter,@arg_f_bid_amount,@arg_f_delivery_days,sysdatetime());insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'New proposal received.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 024. Work | Searches
DECLARE @arg_fid int=41;
select * from SavedSearch where freelancer_id=@arg_fid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 025. Work | Searches/Save search
DECLARE @arg_fid int=41;
DECLARE @arg_f_query_text nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert SavedSearch(freelancer_id,query_text) values(@arg_fid,@arg_f_query_text)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 026. Work | Searches/Delete
DECLARE @arg_search_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete SavedSearch where search_id=@arg_search_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 027. Explore | Talent
select f.*,u.user_id owner,u.display_name,u.bio,u.city,u.country,u.avatar_url,
(select avg(cast(rating as decimal(5,2))) from Review where subject_id=u.user_id) rating,
(select string_agg(name,', ') from Skill s join FreelancerSkill fs on fs.skill_id=s.skill_id where fs.freelancer_id=f.freelancer_id) skills,
(select string_agg(name,', ') from Category s join FreelancerCategory fs on fs.category_id=s.category_id where fs.freelancer_id=f.freelancer_id) category
from FreelancerProfile f join [User] u on f.user_id=u.user_id where u.status='Active' order by f.freelancer_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 028. Explore | Talent/Invite
DECLARE @arg_f_job_id int=121;
DECLARE @arg_cid int=1;
DECLARE @arg_freelancer_id int=41;
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if not exists(select 1 from Job where job_id=@arg_f_job_id and client_id=@arg_cid and job_status='Open') throw 50000,'Choose an open job',1;
insert JobInvitation(job_id,freelancer_id,status,invited_at) values(@arg_f_job_id,@arg_freelancer_id,'Pending',sysdatetime());insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'You have a new job invitation.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 029. Work | Lists
DECLARE @arg_cid int=1;
select * from TalentList where client_id=@arg_cid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 030. Work | Lists/Create list
DECLARE @arg_cid int=1;
DECLARE @arg_f_name nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert TalentList(client_id,name) values(@arg_cid,@arg_f_name)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 031. Explore | Talent/Add to list
DECLARE @arg_f_list_id int=1;
DECLARE @arg_cid int=1;
DECLARE @arg_freelancer_id int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if not exists(select 1 from TalentList where list_id=@arg_f_list_id and client_id=@arg_cid) throw 50000,'Choose your list',1;
insert TalentListMember(list_id,freelancer_id) values(@arg_f_list_id,@arg_freelancer_id)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 032. Work | Shortlist
DECLARE @arg_cid int=1;
select m.*,l.name,u.display_name from TalentListMember m join TalentList l on l.list_id=m.list_id join FreelancerProfile f on f.freelancer_id=m.freelancer_id join [User] u on u.user_id=f.user_id where l.client_id=@arg_cid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 033. Work | Shortlist/Remove
DECLARE @arg_list_id int=1;
DECLARE @arg_freelancer_id int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete TalentListMember where list_id=@arg_list_id and freelancer_id=@arg_freelancer_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 034. Work | Invitations
DECLARE @arg_cid int=1;
DECLARE @arg_fid int=41;
select i.*,j.title,j.description,j.budget,u.display_name from JobInvitation i join Job j on i.job_id=j.job_id join FreelancerProfile f on f.freelancer_id=i.freelancer_id join [User] u on u.user_id=f.user_id where j.client_id=@arg_cid or i.freelancer_id=@arg_fid order by invitation_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 035. Work | Invitations/Accept
DECLARE @arg_invitation_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update JobInvitation set status='Accepted' where invitation_id=@arg_invitation_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 036. Work | Invitations/Decline
DECLARE @arg_invitation_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update JobInvitation set status='Declined' where invitation_id=@arg_invitation_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 037. Work | Proposals
DECLARE @arg_uid int=1;
DECLARE @arg_cid int=1;
DECLARE @arg_fid int=41;
select p.*,j.title,j.job_status,c.user_id buyer,f.user_id provider,u.display_name,
case when c.user_id=@arg_uid then f.user_id else c.user_id end owner
from Proposal p join Job j on p.job_id=j.job_id join ClientProfile c on j.client_id=c.client_id join FreelancerProfile f on f.freelancer_id=p.freelancer_id join [User] u on u.user_id=f.user_id where j.client_id=@arg_cid or p.freelancer_id=@arg_fid order by proposal_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 038. Work | Proposals/Withdraw
DECLARE @arg_proposal_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Proposal set proposal_status='Withdrawn' where proposal_id=@arg_proposal_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 039. Work | Proposals/Reject
DECLARE @arg_proposal_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Proposal set proposal_status='Rejected' where proposal_id=@arg_proposal_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 040. Work | Proposals/Negotiate
DECLARE @arg_proposal_id int=1;
DECLARE @arg_buyer int=1;
DECLARE @arg_provider int=41;
DECLARE @arg_job_id int=121;
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if not exists(select 1 from Negotiation where proposal_id=@arg_proposal_id)
insert Negotiation(client_id,freelancer_id,job_id,proposal_id,opened_at) values(@arg_buyer,@arg_provider,@arg_job_id,@arg_proposal_id,sysdatetime());update Proposal set proposal_status='Negotiating' where proposal_id=@arg_proposal_id;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'Negotiation opened. Check your offers.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 041. Account | Profile
DECLARE @arg_uid int=1;
select display_name,email,city,country,bio,avatar_url from [User] where user_id=@arg_uid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 042. Account | Profile/Edit profile
DECLARE @arg_f_display_name nvarchar(180)=N'Example';
DECLARE @arg_f_city nvarchar(180)=N'Example';
DECLARE @arg_f_country nvarchar(180)=N'Example';
DECLARE @arg_f_bio nvarchar(180)=N'Example';
DECLARE @arg_f_avatar_url nvarchar(180)=N'Example';
DECLARE @arg_uid int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update [User] set display_name=@arg_f_display_name,city=@arg_f_city,country=@arg_f_country,bio=@arg_f_bio,avatar_url=@arg_f_avatar_url where user_id=@arg_uid
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 043. Account | Expertise
DECLARE @arg_fid int=41;
select * from FreelancerProfile where freelancer_id=@arg_fid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 044. Account | Expertise/Edit expertise
DECLARE @arg_f_headline nvarchar(180)=N'Example';
DECLARE @arg_f_hourly_rate decimal(18,2)=10.00;
DECLARE @arg_f_experience_level nvarchar(180)=N'Example';
DECLARE @arg_f_availability nvarchar(180)=N'Example';
DECLARE @arg_fid int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update FreelancerProfile set headline=@arg_f_headline,hourly_rate=@arg_f_hourly_rate,experience_level=@arg_f_experience_level,availability=@arg_f_availability where freelancer_id=@arg_fid
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 045. Account | Company
DECLARE @arg_cid int=1;
select c.industry,p.company_name,p.description from ClientProfile c left join CompanyProfile p on c.client_id=p.client_id where c.client_id=@arg_cid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 046. Account | Company/Edit company
DECLARE @arg_f_industry nvarchar(180)=N'Example';
DECLARE @arg_cid int=1;
DECLARE @arg_f_company_name nvarchar(180)=N'Example';
DECLARE @arg_f_description nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update ClientProfile set industry=@arg_f_industry where client_id=@arg_cid;
update CompanyProfile set company_name=@arg_f_company_name,description=@arg_f_description where client_id=@arg_cid;
if @@rowcount=0 insert CompanyProfile(client_id,company_name,description) values(@arg_cid,@arg_f_company_name,@arg_f_description)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 047. Account | Portfolio
DECLARE @arg_fid int=41;
select * from PortfolioItem where freelancer_id=@arg_fid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 048. System | Public Portfolio
DECLARE @arg_person int=41;
select * from PortfolioItem where freelancer_id=@arg_person
GO

-- 049. Account | Portfolio/Add portfolio
DECLARE @arg_fid int=41;
DECLARE @arg_f_title nvarchar(180)=N'Example';
DECLARE @arg_f_description nvarchar(180)=N'Example';
DECLARE @arg_f_project_url nvarchar(180)=N'Example';
DECLARE @arg_f_image_url nvarchar(180)=N'Example';
DECLARE @arg_f_completed_on date='20270101';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert PortfolioItem(freelancer_id,item_no,title,description,project_url,image_url,completed_on) select @arg_fid,isnull(max(item_no),0)+1,@arg_f_title,@arg_f_description,@arg_f_project_url,@arg_f_image_url,@arg_f_completed_on from PortfolioItem where freelancer_id=@arg_fid
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 050. Account | Portfolio/Edit
DECLARE @arg_f_title nvarchar(180)=N'Example';
DECLARE @arg_f_description nvarchar(180)=N'Example';
DECLARE @arg_f_project_url nvarchar(180)=N'Example';
DECLARE @arg_f_image_url nvarchar(180)=N'Example';
DECLARE @arg_f_completed_on date='20270101';
DECLARE @arg_fid int=41;
DECLARE @arg_item_no int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update PortfolioItem set title=@arg_f_title,description=@arg_f_description,project_url=@arg_f_project_url,image_url=@arg_f_image_url,completed_on=@arg_f_completed_on where freelancer_id=@arg_fid and item_no=@arg_item_no
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 051. Account | Portfolio/Delete
DECLARE @arg_fid int=41;
DECLARE @arg_item_no int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete PortfolioItem where freelancer_id=@arg_fid and item_no=@arg_item_no
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 052. Account | Education
DECLARE @arg_fid int=41;
select * from Education where freelancer_id=@arg_fid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 053. System | Public Education
DECLARE @arg_person int=41;
select * from Education where freelancer_id=@arg_person
GO

-- 054. Account | Education/Add education
DECLARE @arg_fid int=41;
DECLARE @arg_f_institution nvarchar(180)=N'Example';
DECLARE @arg_f_degree nvarchar(180)=N'Example';
DECLARE @arg_f_field_of_study nvarchar(180)=N'Example';
DECLARE @arg_f_start_date date='20270101';
DECLARE @arg_f_end_date date='20270201';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Education(freelancer_id,education_no,institution,degree,field_of_study,start_date,end_date) select @arg_fid,isnull(max(education_no),0)+1,@arg_f_institution,@arg_f_degree,@arg_f_field_of_study,@arg_f_start_date,@arg_f_end_date from Education where freelancer_id=@arg_fid
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 055. Account | Education/Edit
DECLARE @arg_f_institution nvarchar(180)=N'Example';
DECLARE @arg_f_degree nvarchar(180)=N'Example';
DECLARE @arg_f_field_of_study nvarchar(180)=N'Example';
DECLARE @arg_f_start_date date='20270101';
DECLARE @arg_f_end_date date='20270201';
DECLARE @arg_fid int=41;
DECLARE @arg_education_no int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Education set institution=@arg_f_institution,degree=@arg_f_degree,field_of_study=@arg_f_field_of_study,start_date=@arg_f_start_date,end_date=@arg_f_end_date where freelancer_id=@arg_fid and education_no=@arg_education_no
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 056. Account | Education/Delete
DECLARE @arg_fid int=41;
DECLARE @arg_education_no int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete Education where freelancer_id=@arg_fid and education_no=@arg_education_no
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 057. Account | Experience
DECLARE @arg_fid int=41;
select * from Experience where freelancer_id=@arg_fid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 058. System | Public Experience
DECLARE @arg_person int=41;
select * from Experience where freelancer_id=@arg_person
GO

-- 059. Account | Experience/Add experience
DECLARE @arg_fid int=41;
DECLARE @arg_f_company nvarchar(180)=N'Example';
DECLARE @arg_f_job_title nvarchar(180)=N'Example';
DECLARE @arg_f_description nvarchar(180)=N'Example';
DECLARE @arg_f_start_date date='20270101';
DECLARE @arg_f_end_date date='20270201';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Experience(freelancer_id,experience_no,company,job_title,description,start_date,end_date) select @arg_fid,isnull(max(experience_no),0)+1,@arg_f_company,@arg_f_job_title,@arg_f_description,@arg_f_start_date,@arg_f_end_date from Experience where freelancer_id=@arg_fid
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 060. Account | Experience/Edit
DECLARE @arg_f_company nvarchar(180)=N'Example';
DECLARE @arg_f_job_title nvarchar(180)=N'Example';
DECLARE @arg_f_description nvarchar(180)=N'Example';
DECLARE @arg_f_start_date date='20270101';
DECLARE @arg_f_end_date date='20270201';
DECLARE @arg_fid int=41;
DECLARE @arg_experience_no int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Experience set company=@arg_f_company,job_title=@arg_f_job_title,description=@arg_f_description,start_date=@arg_f_start_date,end_date=@arg_f_end_date where freelancer_id=@arg_fid and experience_no=@arg_experience_no
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 061. Account | Experience/Delete
DECLARE @arg_fid int=41;
DECLARE @arg_experience_no int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete Experience where freelancer_id=@arg_fid and experience_no=@arg_experience_no
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 062. Account | Certificates
DECLARE @arg_fid int=41;
select * from Certification where freelancer_id=@arg_fid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 063. System | Public Certificates
DECLARE @arg_person int=41;
select * from Certification where freelancer_id=@arg_person
GO

-- 064. Account | Certificates/Add certificates
DECLARE @arg_fid int=41;
DECLARE @arg_f_name nvarchar(180)=N'Example';
DECLARE @arg_f_issuer nvarchar(180)=N'Example';
DECLARE @arg_f_issue_date date='20270101';
DECLARE @arg_f_expiry_date date='20270201';
DECLARE @arg_f_credential_url nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Certification(freelancer_id,certification_no,name,issuer,issue_date,expiry_date,credential_url) select @arg_fid,isnull(max(certification_no),0)+1,@arg_f_name,@arg_f_issuer,@arg_f_issue_date,@arg_f_expiry_date,@arg_f_credential_url from Certification where freelancer_id=@arg_fid
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 065. Account | Certificates/Edit
DECLARE @arg_f_name nvarchar(180)=N'Example';
DECLARE @arg_f_issuer nvarchar(180)=N'Example';
DECLARE @arg_f_issue_date date='20270101';
DECLARE @arg_f_expiry_date date='20270201';
DECLARE @arg_f_credential_url nvarchar(180)=N'Example';
DECLARE @arg_fid int=41;
DECLARE @arg_certification_no int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Certification set name=@arg_f_name,issuer=@arg_f_issuer,issue_date=@arg_f_issue_date,expiry_date=@arg_f_expiry_date,credential_url=@arg_f_credential_url where freelancer_id=@arg_fid and certification_no=@arg_certification_no
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 066. Account | Certificates/Delete
DECLARE @arg_fid int=41;
DECLARE @arg_certification_no int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete Certification where freelancer_id=@arg_fid and certification_no=@arg_certification_no
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 067. Account | My Skills
DECLARE @arg_fid int=41;
select x.*,y.name from FreelancerSkill x join Skill y on x.skill_id=y.skill_id where freelancer_id=@arg_fid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 068. Account | My Skills/Add skill
DECLARE @arg_fid int=41;
DECLARE @arg_f_skill_id int=1;
DECLARE @arg_f_proficiency_level nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert FreelancerSkill(freelancer_id,skill_id,proficiency_level) values(@arg_fid,@arg_f_skill_id, @arg_f_proficiency_level)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 069. Account | My Skills/Remove
DECLARE @arg_fid int=41;
DECLARE @arg_skill_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete FreelancerSkill where freelancer_id=@arg_fid and skill_id=@arg_skill_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 070. Account | My Languages
DECLARE @arg_uid int=1;
select x.*,y.name from UserLanguage x join Language y on x.language_id=y.language_id where user_id=@arg_uid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 071. Account | My Languages/Add language
DECLARE @arg_uid int=1;
DECLARE @arg_f_language_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert UserLanguage(user_id,language_id) values(@arg_uid,@arg_f_language_id)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 072. Account | My Languages/Remove
DECLARE @arg_uid int=1;
DECLARE @arg_language_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete UserLanguage where user_id=@arg_uid and language_id=@arg_language_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 073. Account | My Specialties
DECLARE @arg_fid int=41;
select x.*,y.name from FreelancerCategory x join Category y on x.category_id=y.category_id where freelancer_id=@arg_fid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 074. Account | My Specialties/Add category
DECLARE @arg_fid int=41;
DECLARE @arg_f_category_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert FreelancerCategory(freelancer_id,category_id) values(@arg_fid,@arg_f_category_id)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 075. Account | My Specialties/Remove
DECLARE @arg_fid int=41;
DECLARE @arg_category_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete FreelancerCategory where freelancer_id=@arg_fid and category_id=@arg_category_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 076. Explore | Services
select s.*,s.seller_id owner,u.display_name,u.country,
(select min(price) from Package where service_id=s.service_id and availability=1 and request_id is null) price,
(select avg(cast(rating as decimal(5,2))) from Review where subject_id=s.seller_id) rating
from Service s join [User] u on u.user_id=s.seller_id where listing_status='Published' and u.status='Active' order by service_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 077. Work | My services
DECLARE @arg_uid int=1;
select s.*,s.seller_id owner,u.display_name,u.country,
(select min(price) from Package where service_id=s.service_id and availability=1 and request_id is null) price,
(select avg(cast(rating as decimal(5,2))) from Review where subject_id=s.seller_id) rating
from Service s join [User] u on u.user_id=s.seller_id where seller_id=@arg_uid order by service_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 078. Work | My services/Create service
DECLARE @arg_uid int=1;
DECLARE @arg_f_title nvarchar(180)=N'Example';
DECLARE @arg_f_category nvarchar(180)=N'Example';
DECLARE @arg_f_details nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Service(seller_id,title,category,details,listing_status,created_at) values(@arg_uid,@arg_f_title,@arg_f_category,@arg_f_details,'Published',sysdatetime())
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 079. Work | My services/Edit listing
DECLARE @arg_f_title nvarchar(180)=N'Example';
DECLARE @arg_f_category nvarchar(180)=N'Example';
DECLARE @arg_f_details nvarchar(180)=N'Example';
DECLARE @arg_f_listing_status nvarchar(180)=N'Published';
DECLARE @arg_service_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Service set title=@arg_f_title,category=@arg_f_category,details=@arg_f_details,listing_status=@arg_f_listing_status where service_id=@arg_service_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 080. Work | My services/Add package
DECLARE @arg_service_id int=1;
DECLARE @arg_f_title nvarchar(180)=N'Example';
DECLARE @arg_f_scope_text nvarchar(180)=N'Example';
DECLARE @arg_f_price decimal(18,2)=10.00;
DECLARE @arg_f_delivery_days int=1;
DECLARE @arg_f_free_revisions int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Package(service_id,title,scope_text,price,currency,delivery_days,free_revisions,availability) values(@arg_service_id,@arg_f_title,@arg_f_scope_text,@arg_f_price,'USD',@arg_f_delivery_days,@arg_f_free_revisions,1)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 081. Work | My services/Add FAQ
DECLARE @arg_service_id int=1;
DECLARE @arg_f_question nvarchar(180)=N'Example';
DECLARE @arg_f_answer nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert FAQ(service_id,question,answer) values(@arg_service_id,@arg_f_question,@arg_f_answer)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 082. Explore | FAQs
DECLARE @arg_uid int=1;
select q.*,s.seller_id owner from FAQ q join Service s on q.service_id=s.service_id where s.seller_id=@arg_uid or listing_status='Published' order by faq_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 083. Explore | FAQs/Delete
DECLARE @arg_faq_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete FAQ where faq_id=@arg_faq_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 084. Explore | Packages
DECLARE @arg_uid int=1;
select p.*,s.seller_id owner,s.title service_name,s.listing_status from Package p join Service s on s.service_id=p.service_id left join CustomRequest r on r.request_id=p.request_id where s.seller_id=@arg_uid or (s.listing_status='Published' and p.availability=1 and (p.request_id is null or r.client_id=@arg_uid)) order by package_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 085. Explore | Packages/Edit package
DECLARE @arg_f_title nvarchar(180)=N'Example';
DECLARE @arg_f_scope_text nvarchar(180)=N'Example';
DECLARE @arg_f_price decimal(18,2)=10.00;
DECLARE @arg_f_delivery_days int=1;
DECLARE @arg_f_free_revisions int=1;
DECLARE @arg_f_available int=1;
DECLARE @arg_package_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Package set title=@arg_f_title,scope_text=@arg_f_scope_text,price=@arg_f_price,delivery_days=@arg_f_delivery_days,free_revisions=@arg_f_free_revisions,availability=@arg_f_available where package_id=@arg_package_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 086. Explore | Services/Custom request
DECLARE @arg_service_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_f_requirements nvarchar(180)=N'Example';
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert CustomRequest(service_id,client_id,requirements,requested_at,request_status) values(@arg_service_id,@arg_uid,@arg_f_requirements,sysdatetime(),'Pending');insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'New custom request.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 087. Work | Requests
DECLARE @arg_uid int=1;
select r.*,s.title,s.seller_id from CustomRequest r join Service s on s.service_id=r.service_id where r.client_id=@arg_uid or s.seller_id=@arg_uid order by request_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 088. Work | Requests/Quote
DECLARE @arg_service_id int=1;
DECLARE @arg_request_id int=1;
DECLARE @arg_f_title nvarchar(180)=N'Example';
DECLARE @arg_f_scope_text nvarchar(180)=N'Example';
DECLARE @arg_f_price decimal(18,2)=10.00;
DECLARE @arg_f_delivery_days int=1;
DECLARE @arg_f_free_revisions int=1;
DECLARE @arg_client_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Package(service_id,request_id,title,scope_text,price,currency,delivery_days,free_revisions,availability) values(@arg_service_id,@arg_request_id,@arg_f_title,@arg_f_scope_text,@arg_f_price,'USD',@arg_f_delivery_days,@arg_f_free_revisions,1);update CustomRequest set request_status='Quoted' where request_id=@arg_request_id;insert Notification(user_id,type,content,created_at) select @arg_client_id,'DownWork',N'Custom package ready in Packages.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_client_id and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 089. Explore | Packages/Order package
DECLARE @arg_package_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_price decimal(18,2)=10.00;
DECLARE @arg_currency nvarchar(180)=N'USD';
DECLARE @arg_scope_text nvarchar(180)=N'Example';
DECLARE @arg_delivery_days int=1;
DECLARE @arg_free_revisions int=1;
DECLARE @arg_f_requirements nvarchar(180)=N'Example';
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert ServiceOrder(package_id,buyer_id,price,currency,scope_text,delivery_days,free_revisions,requirements,ordered_at,started_at,order_status)
values(@arg_package_id,@arg_uid,@arg_price,@arg_currency,@arg_scope_text,@arg_delivery_days,@arg_free_revisions,@arg_f_requirements,sysdatetime(),sysdatetime(),'In progress');
declare @ord int=scope_identity();
declare @base decimal(18,2)=@arg_price, @payer int=@arg_uid, @payee int=@arg_owner,
@fee decimal(8,3)=(select top 1 percentage from FeeRate where fee_type='Client fee' and effective_from<=getdate() order by effective_from desc,rate_id desc),
@comm decimal(8,3)=(select top 1 percentage from FeeRate where fee_type='Commission' and effective_from<=getdate() order by effective_from desc,rate_id desc);
declare @cost decimal(18,2)=round(@base*@fee/100,2);
update Wallet set available_bal=available_bal-@base-@cost where user_id=@payer and available_bal>=@base+@cost;
if @@rowcount=0 throw 50000,'Insufficient balance including client fee. Deposit in Wallet.',1;
insert Escrow(payer_id,payee_id,source_type,source_id,stage_no,base_amount,client_fee_rate,commission_rate,client_fee,commission,status,contract_id,week_id,order_id)
values(@payer,@payee,'Order',@ord,null,@base,@fee,@comm,@cost,round(@base*@comm/100,2),'Held',null,null,@ord);
declare @esc int=scope_identity();
insert WalletTransaction(wallet_id,type,direction,amount,created_at,escrow_id) select wallet_id,'Escrow','Debit',@base+@cost,sysdatetime(),@esc from Wallet where user_id=@payer;
insert Invoice(escrow_id,doc_type,number) values(@esc,'Invoice',concat('DW-',newid()));
;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'New funded order.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 090. Work | Orders
DECLARE @arg_uid int=1;
select o.*,s.title,s.seller_id provider,o.buyer_id buyer,case when buyer_id=@arg_uid then seller_id else buyer_id end owner from ServiceOrder o join Package p on o.package_id=p.package_id join Service s on s.service_id=p.service_id where buyer_id=@arg_uid or seller_id=@arg_uid order by order_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 091. Work | Offers
DECLARE @arg_uid int=1;
select n.negotiation_id,n.job_id,n.proposal_id,n.client_id buyer,n.freelancer_id provider,j.title,j.job_status,p.proposal_status,case when n.client_id=@arg_uid then n.freelancer_id else n.client_id end owner,
o.version_no,o.sender_id,o.basis,o.price_or_rate,o.weekly_cap,o.starts_on,o.ends_on,o.offer_status,
(select string_agg(terms,' | ') from Clause where negotiation_id=n.negotiation_id and version_no=o.version_no) terms
from Negotiation n left join Job j on n.job_id=j.job_id left join Proposal p on n.proposal_id=p.proposal_id outer apply(select top 1 * from Offer where negotiation_id=n.negotiation_id order by version_no desc)o where @arg_uid in(n.client_id,n.freelancer_id) order by n.negotiation_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 092. Work | Offers/Make offer
DECLARE @arg_version_no int=1;
DECLARE @arg_f_basis nvarchar(180)=N'Fixed';
DECLARE @arg_f_weekly_cap int=1;
DECLARE @arg_negotiation_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_f_price_or_rate decimal(18,2)=10.00;
DECLARE @arg_f_starts_on date='20270101';
DECLARE @arg_f_ends_on date='20270201';
DECLARE @arg_f_terms nvarchar(180)=N'Example';
DECLARE @arg_title nvarchar(180)=N'Example';
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 declare @v int=isnull(@arg_version_no,0)+1;
if @arg_f_basis='Hourly' and @arg_f_weekly_cap is null throw 50000,'Specify weekly hours',1;
update Offer set offer_status='Superseded' where negotiation_id=@arg_negotiation_id and offer_status='Pending';
insert Offer(negotiation_id,version_no,sender_id,basis,price_or_rate,currency,weekly_cap,starts_on,ends_on,offer_status,sent_at)
values(@arg_negotiation_id,@v,@arg_uid,@arg_f_basis,@arg_f_price_or_rate,'USD',@arg_f_weekly_cap,@arg_f_starts_on,@arg_f_ends_on,'Pending',sysdatetime());
insert Clause(negotiation_id,version_no,kind,terms) values(@arg_negotiation_id,@v,'Scope',@arg_f_terms);
if @arg_f_basis='Fixed' insert OfferStage(stage_no,negotiation_id,version_no,title,details,amount,due_on) values(1,@arg_negotiation_id,@v,@arg_title,@arg_f_terms,@arg_f_price_or_rate,@arg_f_ends_on);;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'New offer ready to review.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 093. Work | Offers/Decline
DECLARE @arg_negotiation_id int=1;
DECLARE @arg_version_no int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Offer set offer_status='Declined' where negotiation_id=@arg_negotiation_id and version_no=@arg_version_no
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 094. Work | Offers/Accept offer
DECLARE @arg_negotiation_id int=1;
DECLARE @arg_version_no int=1;
DECLARE @arg_job_id int=121;
DECLARE @arg_proposal_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_ends_on date='20270201';
DECLARE @arg_price_or_rate decimal(18,2)=10.00;
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Offer set offer_status='Accepted' where negotiation_id=@arg_negotiation_id and version_no=@arg_version_no;
update Job set job_status='In progress' where job_id=@arg_job_id;
update Proposal set proposal_status='Accepted' where proposal_id=@arg_proposal_id;
insert Contract(negotiation_id,version_no,job_id,proposal_id,accepted_by,accepted_at,contract_status,current_end,current_rate_or_total)
values(@arg_negotiation_id,@arg_version_no,@arg_job_id,@arg_proposal_id,@arg_uid,sysdatetime(),'Active',@arg_ends_on,@arg_price_or_rate);
declare @ct int=scope_identity();
insert ContractEvent(contract_id,actor_id,event_type,details,occurred_at) values(@ct,@arg_uid,'Accepted','Contract started',sysdatetime());
insert Milestone(contract_id,stage_no,title,details,amount,due_on,stage_status) select @ct,stage_no,title,details,amount,due_on,'Pending' from OfferStage where negotiation_id=@arg_negotiation_id and version_no=@arg_version_no;;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'Offer accepted. Check Contracts for next steps.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 095. Work | Contracts
DECLARE @arg_uid int=1;
select c.*,j.title,o.basis,o.weekly_cap,n.client_id buyer,n.freelancer_id provider,case when n.client_id=@arg_uid then n.freelancer_id else n.client_id end owner from Contract c join Negotiation n on n.negotiation_id=c.negotiation_id join Offer o on o.negotiation_id=c.negotiation_id and o.version_no=c.version_no left join Job j on j.job_id=c.job_id  where @arg_uid in(n.client_id,n.freelancer_id) order by c.contract_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 096. Work | Contracts/Fund week
DECLARE @arg_f_hour_limit int=1;
DECLARE @arg_weekly_cap int=1;
DECLARE @arg_contract_id int=1;
DECLARE @arg_f_week_start date='20270101';
DECLARE @arg_current_rate_or_total decimal(18,2)=10.00;
DECLARE @arg_buyer int=1;
DECLARE @arg_provider int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if @arg_f_hour_limit>@arg_weekly_cap throw 50000,'Weekly cap exceeded',1;
insert WorkWeek(contract_id,week_start,rate,hour_limit) values(@arg_contract_id,@arg_f_week_start,@arg_current_rate_or_total,@arg_f_hour_limit);
declare @wk int=scope_identity();
declare @base decimal(18,2)=@arg_current_rate_or_total * @arg_f_hour_limit, @payer int=@arg_buyer, @payee int=@arg_provider,
@fee decimal(8,3)=(select top 1 percentage from FeeRate where fee_type='Client fee' and effective_from<=getdate() order by effective_from desc,rate_id desc),
@comm decimal(8,3)=(select top 1 percentage from FeeRate where fee_type='Commission' and effective_from<=getdate() order by effective_from desc,rate_id desc);
declare @cost decimal(18,2)=round(@base*@fee/100,2);
update Wallet set available_bal=available_bal-@base-@cost where user_id=@payer and available_bal>=@base+@cost;
if @@rowcount=0 throw 50000,'Insufficient balance including client fee. Deposit in Wallet.',1;
insert Escrow(payer_id,payee_id,source_type,source_id,stage_no,base_amount,client_fee_rate,commission_rate,client_fee,commission,status,contract_id,week_id,order_id)
values(@payer,@payee,'Week',@wk,null,@base,@fee,@comm,@cost,round(@base*@comm/100,2),'Held',null,@wk,null);
declare @esc int=scope_identity();
insert WalletTransaction(wallet_id,type,direction,amount,created_at,escrow_id) select wallet_id,'Escrow','Debit',@base+@cost,sysdatetime(),@esc from Wallet where user_id=@payer;
insert Invoice(escrow_id,doc_type,number) values(@esc,'Invoice',concat('DW-',newid()));
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 097. Work | Contracts/Add milestone
DECLARE @arg_contract_id int=1;
DECLARE @arg_f_title nvarchar(180)=N'Example';
DECLARE @arg_f_details nvarchar(180)=N'Example';
DECLARE @arg_f_amount decimal(18,2)=10.00;
DECLARE @arg_f_due_on date='20270201';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Milestone(contract_id,stage_no,title,details,amount,due_on,stage_status) select @arg_contract_id,isnull(max(stage_no),0)+1,@arg_f_title,@arg_f_details,@arg_f_amount,@arg_f_due_on,'Pending' from Milestone where contract_id=@arg_contract_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 098. Work | Contracts/Request change
DECLARE @arg_contract_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_f_proposed_terms nvarchar(180)=N'Example';
DECLARE @arg_f_new_end date='20270201';
DECLARE @arg_f_new_price decimal(18,2)=10.00;
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert ChangeRequest(contract_id,requested_by,kind,proposed_terms,new_end,new_price,decision,requested_at) values(@arg_contract_id,@arg_uid,'Terms',@arg_f_proposed_terms,@arg_f_new_end,@arg_f_new_price,'Pending',sysdatetime());insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'Contract change requested.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 099. Work | Changes
DECLARE @arg_uid int=1;
select x.*,j.title,c.contract_status from Contract c join Negotiation n on n.negotiation_id=c.negotiation_id join Offer o on o.negotiation_id=c.negotiation_id and o.version_no=c.version_no left join Job j on j.job_id=c.job_id  join ChangeRequest x on c.contract_id=x.contract_id  where @arg_uid in(n.client_id,n.freelancer_id) order by change_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 100. Work | Changes/Approve
DECLARE @arg_uid int=1;
DECLARE @arg_change_id int=1;
DECLARE @arg_new_end date='20270201';
DECLARE @arg_new_price decimal(18,2)=10.00;
DECLARE @arg_contract_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update ChangeRequest set decided_by=@arg_uid,decision='Approved',decided_at=sysdatetime() where change_id=@arg_change_id;update Contract set current_end=@arg_new_end,current_rate_or_total=@arg_new_price where contract_id=@arg_contract_id;
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 101. Work | Changes/Decline
DECLARE @arg_uid int=1;
DECLARE @arg_change_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update ChangeRequest set decided_by=@arg_uid,decision='Declined',decided_at=sysdatetime() where change_id=@arg_change_id;
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 102. Work | Milestones
DECLARE @arg_uid int=1;
select m.*,c.contract_status,n.client_id buyer,n.freelancer_id provider,case when n.client_id=@arg_uid then n.freelancer_id else n.client_id end owner from Contract c join Negotiation n on n.negotiation_id=c.negotiation_id join Offer o on o.negotiation_id=c.negotiation_id and o.version_no=c.version_no left join Job j on j.job_id=c.job_id  join Milestone m on m.contract_id=c.contract_id  where @arg_uid in(n.client_id,n.freelancer_id) order by m.contract_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 103. Work | Milestones/Fund milestone
DECLARE @arg_amount decimal(18,2)=10.00;
DECLARE @arg_buyer int=1;
DECLARE @arg_provider int=41;
DECLARE @arg_contract_id int=1;
DECLARE @arg_stage_no int=1;
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 declare @base decimal(18,2)=@arg_amount, @payer int=@arg_buyer, @payee int=@arg_provider,
@fee decimal(8,3)=(select top 1 percentage from FeeRate where fee_type='Client fee' and effective_from<=getdate() order by effective_from desc,rate_id desc),
@comm decimal(8,3)=(select top 1 percentage from FeeRate where fee_type='Commission' and effective_from<=getdate() order by effective_from desc,rate_id desc);
declare @cost decimal(18,2)=round(@base*@fee/100,2);
update Wallet set available_bal=available_bal-@base-@cost where user_id=@payer and available_bal>=@base+@cost;
if @@rowcount=0 throw 50000,'Insufficient balance including client fee. Deposit in Wallet.',1;
insert Escrow(payer_id,payee_id,source_type,source_id,stage_no,base_amount,client_fee_rate,commission_rate,client_fee,commission,status,contract_id,week_id,order_id)
values(@payer,@payee,'Milestone',@arg_contract_id,@arg_stage_no,@base,@fee,@comm,@cost,round(@base*@comm/100,2),'Held',@arg_contract_id,null,null);
declare @esc int=scope_identity();
insert WalletTransaction(wallet_id,type,direction,amount,created_at,escrow_id) select wallet_id,'Escrow','Debit',@base+@cost,sysdatetime(),@esc from Wallet where user_id=@payer;
insert Invoice(escrow_id,doc_type,number) values(@esc,'Invoice',concat('DW-',newid()));
update Milestone set stage_status='Funded' where contract_id=@arg_contract_id and stage_no=@arg_stage_no;;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'Milestone funded.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 104. Work | Weeks
DECLARE @arg_uid int=1;
select w.*,j.title,c.contract_status,e.status,n.client_id buyer,n.freelancer_id provider,case when n.client_id=@arg_uid then n.freelancer_id else n.client_id end owner from Contract c join Negotiation n on n.negotiation_id=c.negotiation_id join Offer o on o.negotiation_id=c.negotiation_id and o.version_no=c.version_no left join Job j on j.job_id=c.job_id  join WorkWeek w on w.contract_id=c.contract_id join Escrow e on e.week_id=w.week_id  where @arg_uid in(n.client_id,n.freelancer_id) order by week_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 105. Work | Weeks/Log hours
DECLARE @arg_f_hours_worked decimal(18,2)=10.00;
DECLARE @arg_hour_limit int=1;
DECLARE @arg_week_id int=1;
DECLARE @arg_f_work_notes nvarchar(180)=N'Example';
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if @arg_f_hours_worked>@arg_hour_limit or exists(select 1 from Timesheet where week_id=@arg_week_id and decision in ('Pending','Approved')) throw 50000,'Check hours and existing timesheets',1;
insert Timesheet(week_id,hours_worked,work_notes,submitted_at,decision) values(@arg_week_id,@arg_f_hours_worked,@arg_f_work_notes,sysdatetime(),'Pending');insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'Timesheet submitted.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 106. Work | Timesheets
DECLARE @arg_uid int=1;
select t.*,w.contract_id,w.rate,e.escrow_id,e.status,n.client_id buyer,n.freelancer_id provider,case when n.client_id=@arg_uid then n.freelancer_id else n.client_id end owner from Contract c join Negotiation n on n.negotiation_id=c.negotiation_id join Offer o on o.negotiation_id=c.negotiation_id and o.version_no=c.version_no left join Job j on j.job_id=c.job_id  join WorkWeek w on w.contract_id=c.contract_id join Timesheet t on t.week_id=w.week_id join Escrow e on e.week_id=w.week_id  where @arg_uid in(n.client_id,n.freelancer_id) order by timesheet_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 107. Work | Orders/Submit work
DECLARE @arg_order_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_f_message_text nvarchar(180)=N'Example';
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if exists(select 1 from Submission where order_id=@arg_order_id and isnull(stage_no,0)=isnull(null,0) and decision='Pending') throw 50000,'Submission awaiting review',1;
 insert Submission(order_id,stage_no,author_id,message_text,submitted_at,decision) values(@arg_order_id,null,@arg_uid,@arg_f_message_text,sysdatetime(),'Pending');insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'Delivery submitted for review.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 108. Work | Milestones/Submit work
DECLARE @arg_contract_id int=1;
DECLARE @arg_stage_no int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_f_message_text nvarchar(180)=N'Example';
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if exists(select 1 from Submission where contract_id=@arg_contract_id and isnull(stage_no,0)=isnull(@arg_stage_no,0) and decision='Pending') throw 50000,'Submission awaiting review',1;
 insert Submission(contract_id,stage_no,author_id,message_text,submitted_at,decision) values(@arg_contract_id,@arg_stage_no,@arg_uid,@arg_f_message_text,sysdatetime(),'Pending');insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'Delivery submitted for review.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 109. Work | Deliveries
DECLARE @arg_uid int=1;
select s.*,e.escrow_id,e.status,e.payer_id buyer,e.payee_id provider,case when e.payer_id=@arg_uid then e.payee_id else e.payer_id end owner
from Submission s join Escrow e on e.order_id=s.order_id or (e.contract_id=s.contract_id and e.stage_no=s.stage_no) where @arg_uid in(e.payer_id,e.payee_id) order by submission_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 110. Work | Deliveries/Approve & release
DECLARE @arg_escrow_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_f_feedback nvarchar(180)=N'Example';
DECLARE @arg_submission_id int=1;
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 declare @payment table(id int,buyer int,seller int,back decimal(18,2),fee decimal(18,2),net decimal(18,2),ord int,ct int,stage int);
insert @payment select e.escrow_id,e.payer_id,e.payee_id,round(e.base_amount*x.frac,2),round(e.client_fee*x.frac,2),
(e.base_amount-e.commission)-round((e.base_amount-e.commission)*x.frac,2),e.order_id,e.contract_id,e.stage_no
from Escrow e left join WorkWeek w on e.week_id=w.week_id cross apply(select 0.0 frac)x where e.status='Held' and (e.escrow_id=@arg_escrow_id and not exists(select 1 from Dispute d where (d.order_id=e.order_id or d.contract_id=coalesce(e.contract_id,w.contract_id)) and d.status='Open'));
if not exists(select 1 from @payment) throw 50000,'No eligible held funds',1;
update e set status=case when p.back=e.base_amount then 'Refunded' else 'Released' end,released_by=@arg_uid from Escrow e join @payment p on e.escrow_id=p.id;
insert Refund(escrow_id,amount,client_fee_returned,reason) select id,back,fee,'Unused hours' from @payment where back>0;
declare @credits table(id int,person int,amount decimal(18,2),kind varchar(20));
insert @credits select id,buyer,back+fee,'Refund' from @payment where back+fee>0 union all select id,seller,net,'Release' from @payment where net>0;
update w set available_bal=available_bal+v.total from Wallet w join (select person,sum(amount) total from @credits group by person)v on v.person=w.user_id;
insert WalletTransaction(wallet_id,type,direction,amount,created_at,escrow_id) select w.wallet_id,x.kind,'Credit',x.amount,sysdatetime(),x.id from @credits x join Wallet w on w.user_id=x.person;
update ServiceOrder set order_status='Completed' where order_id in(select ord from @payment);
update m set stage_status='Approved' from Milestone m join @payment p on m.contract_id=p.ct and m.stage_no=p.stage;
update Submission set decision='Approved',feedback=@arg_f_feedback,reviewed_at=sysdatetime(),reviewer_id=@arg_uid where submission_id=@arg_submission_id;;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'Your work was reviewed.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 111. Work | Deliveries/Request revision
DECLARE @arg_f_feedback nvarchar(180)=N'Example';
DECLARE @arg_uid int=1;
DECLARE @arg_submission_id int=1;
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Submission set decision='Revision',feedback=@arg_f_feedback,reviewed_at=sysdatetime(),reviewer_id=@arg_uid where submission_id=@arg_submission_id;;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'Your work was reviewed.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 112. Work | Timesheets/Approve & release
DECLARE @arg_hours_worked decimal(18,2)=10.00;
DECLARE @arg_escrow_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_f_feedback nvarchar(180)=N'Example';
DECLARE @arg_timesheet_id int=1;
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 declare @payment table(id int,buyer int,seller int,back decimal(18,2),fee decimal(18,2),net decimal(18,2),ord int,ct int,stage int);
insert @payment select e.escrow_id,e.payer_id,e.payee_id,round(e.base_amount*x.frac,2),round(e.client_fee*x.frac,2),
(e.base_amount-e.commission)-round((e.base_amount-e.commission)*x.frac,2),e.order_id,e.contract_id,e.stage_no
from Escrow e left join WorkWeek w on e.week_id=w.week_id cross apply(select 1.0-cast(@arg_hours_worked as decimal(18,6))/w.hour_limit frac)x where e.status='Held' and (e.escrow_id=@arg_escrow_id and not exists(select 1 from Dispute d where (d.order_id=e.order_id or d.contract_id=coalesce(e.contract_id,w.contract_id)) and d.status='Open'));
if not exists(select 1 from @payment) throw 50000,'No eligible held funds',1;
update e set status=case when p.back=e.base_amount then 'Refunded' else 'Released' end,released_by=@arg_uid from Escrow e join @payment p on e.escrow_id=p.id;
insert Refund(escrow_id,amount,client_fee_returned,reason) select id,back,fee,'Unused hours' from @payment where back>0;
declare @credits table(id int,person int,amount decimal(18,2),kind varchar(20));
insert @credits select id,buyer,back+fee,'Refund' from @payment where back+fee>0 union all select id,seller,net,'Release' from @payment where net>0;
update w set available_bal=available_bal+v.total from Wallet w join (select person,sum(amount) total from @credits group by person)v on v.person=w.user_id;
insert WalletTransaction(wallet_id,type,direction,amount,created_at,escrow_id) select w.wallet_id,x.kind,'Credit',x.amount,sysdatetime(),x.id from @credits x join Wallet w on w.user_id=x.person;
update ServiceOrder set order_status='Completed' where order_id in(select ord from @payment);
update m set stage_status='Approved' from Milestone m join @payment p on m.contract_id=p.ct and m.stage_no=p.stage;
update Timesheet set decision='Approved',feedback=@arg_f_feedback,reviewed_at=sysdatetime() where timesheet_id=@arg_timesheet_id;;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'Your work was reviewed.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 113. Work | Timesheets/Request revision
DECLARE @arg_f_feedback nvarchar(180)=N'Example';
DECLARE @arg_timesheet_id int=1;
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Timesheet set decision='Revision',feedback=@arg_f_feedback,reviewed_at=sysdatetime() where timesheet_id=@arg_timesheet_id;;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'Your work was reviewed.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 114. Work | Contracts/Complete contract
DECLARE @arg_contract_id int=1;
DECLARE @arg_job_id int=121;
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if exists(select 1 from Escrow e left join WorkWeek w on e.week_id=w.week_id where coalesce(e.contract_id,w.contract_id)=@arg_contract_id and e.status='Held') or exists(select 1 from Milestone where contract_id=@arg_contract_id and stage_status!='Approved') throw 50000,'Finish outstanding work first',1;
update Contract set contract_status='Completed' where contract_id=@arg_contract_id;
update Job set job_status='Completed' where job_id=@arg_job_id;;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'Contract completed.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 115. Work | Orders/Review
DECLARE @arg_uid int=1;
DECLARE @arg_owner int=41;
DECLARE @arg_order_id int=1;
DECLARE @arg_f_rating int=1;
DECLARE @arg_f_comment nvarchar(180)=N'Example';
DECLARE @arg_f_quality int=1;
DECLARE @arg_f_communication int=1;
DECLARE @arg_f_deadlines int=1;
DECLARE @arg_f_professionalism int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Review(author_id,subject_id,order_id,rating,comment,quality,communication,deadlines,professionalism,created_at)
 values(@arg_uid,@arg_owner,@arg_order_id,@arg_f_rating,@arg_f_comment,@arg_f_quality,@arg_f_communication,@arg_f_deadlines,@arg_f_professionalism,sysdatetime());insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'New review received.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 116. Work | Orders/Dispute
DECLARE @arg_order_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_f_reason nvarchar(180)=N'Example';
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if exists(select 1 from Dispute where order_id=@arg_order_id and status='Open') throw 50000,'Already disputed',1;
 if not exists(select 1 from Escrow e left join WorkWeek w on w.week_id=e.week_id where e.order_id=@arg_order_id and e.status='Held') throw 50000,'Disputes require held funds',1;
 insert Dispute(opened_by,order_id,status,reason,opened_at) values(@arg_uid,@arg_order_id,'Open',@arg_f_reason,sysdatetime());insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'Dispute opened.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 117. Work | Contracts/Review
DECLARE @arg_uid int=1;
DECLARE @arg_owner int=41;
DECLARE @arg_contract_id int=1;
DECLARE @arg_f_rating int=1;
DECLARE @arg_f_comment nvarchar(180)=N'Example';
DECLARE @arg_f_quality int=1;
DECLARE @arg_f_communication int=1;
DECLARE @arg_f_deadlines int=1;
DECLARE @arg_f_professionalism int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Review(author_id,subject_id,contract_id,rating,comment,quality,communication,deadlines,professionalism,created_at)
 values(@arg_uid,@arg_owner,@arg_contract_id,@arg_f_rating,@arg_f_comment,@arg_f_quality,@arg_f_communication,@arg_f_deadlines,@arg_f_professionalism,sysdatetime());insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'New review received.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 118. Work | Contracts/Dispute
DECLARE @arg_contract_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_f_reason nvarchar(180)=N'Example';
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if exists(select 1 from Dispute where contract_id=@arg_contract_id and status='Open') throw 50000,'Already disputed',1;
 if not exists(select 1 from Escrow e left join WorkWeek w on w.week_id=e.week_id where coalesce(e.contract_id,w.contract_id)=@arg_contract_id and e.status='Held') throw 50000,'Disputes require held funds',1;
 insert Dispute(opened_by,contract_id,status,reason,opened_at) values(@arg_uid,@arg_contract_id,'Open',@arg_f_reason,sysdatetime());insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'Dispute opened.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 119. Explore | Reviews
select r.*,u.display_name,v.display_name recipient,b.body reply from Review r join [User] u on r.author_id=u.user_id join [User] v on r.subject_id=v.user_id left join ReviewReply b on b.review_id=r.review_id order by review_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 120. Explore | Reviews/Reply
DECLARE @arg_review_id int=1;
DECLARE @arg_f_body nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert ReviewReply(review_id,created_at,body) values(@arg_review_id,sysdatetime(),@arg_f_body)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 121. Explore | Reviews/Edit review
DECLARE @arg_f_rating int=1;
DECLARE @arg_f_comment nvarchar(180)=N'Example';
DECLARE @arg_review_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Review set rating=@arg_f_rating,comment=@arg_f_comment,edited_at=sysdatetime() where review_id=@arg_review_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 122. Support | Disputes
DECLARE @arg_resolve int=1;
DECLARE @arg_uid int=1;
select d.*,r.notes,r.client_refund_pct from Dispute d left join Ruling r on d.dispute_id=r.dispute_id where @arg_resolve=1 or d.opened_by=@arg_uid or exists(select 1 from Escrow e left join WorkWeek w on e.week_id=w.week_id where @arg_uid in(e.payer_id,e.payee_id) and (d.order_id=e.order_id or d.contract_id=coalesce(e.contract_id,w.contract_id))) order by d.dispute_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 123. Support | Disputes/Add evidence
DECLARE @arg_dispute_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_f_description nvarchar(180)=N'Example';
DECLARE @arg_f_file_url nvarchar(180)=N'https://example.org/';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Evidence(dispute_id,evidence_no,submitted_by,description,file_url,submitted_at) select @arg_dispute_id,isnull(max(evidence_no),0)+1,@arg_uid,@arg_f_description,@arg_f_file_url,sysdatetime() from Evidence where dispute_id=@arg_dispute_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 124. System | Evidence
DECLARE @arg_dispute_id int=1;
select * from Evidence where dispute_id=@arg_dispute_id
GO

-- 125. Support | Disputes/Resolve
DECLARE @arg_f_client_refund_pct decimal(18,2)=10.00;
DECLARE @arg_order_id int=1;
DECLARE @arg_contract_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_f_notes nvarchar(180)=N'Example';
DECLARE @arg_dispute_id int=1;
DECLARE @arg_aid int=161;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 declare @payment table(id int,buyer int,seller int,back decimal(18,2),fee decimal(18,2),net decimal(18,2),ord int,ct int,stage int);
insert @payment select e.escrow_id,e.payer_id,e.payee_id,round(e.base_amount*x.frac,2),round(e.client_fee*x.frac,2),
(e.base_amount-e.commission)-round((e.base_amount-e.commission)*x.frac,2),e.order_id,e.contract_id,e.stage_no
from Escrow e left join WorkWeek w on e.week_id=w.week_id cross apply(select cast(@arg_f_client_refund_pct as decimal(9,4))/100.0 frac)x where e.status='Held' and (e.order_id=@arg_order_id or coalesce(e.contract_id,w.contract_id)=@arg_contract_id);
if not exists(select 1 from @payment) throw 50000,'No eligible held funds',1;
update e set status=case when p.back=e.base_amount then 'Refunded' else 'Released' end,released_by=@arg_uid from Escrow e join @payment p on e.escrow_id=p.id;
insert Refund(escrow_id,amount,client_fee_returned,reason) select id,back,fee,@arg_f_notes from @payment where back>0;
declare @credits table(id int,person int,amount decimal(18,2),kind varchar(20));
insert @credits select id,buyer,back+fee,'Refund' from @payment where back+fee>0 union all select id,seller,net,'Release' from @payment where net>0;
update w set available_bal=available_bal+v.total from Wallet w join (select person,sum(amount) total from @credits group by person)v on v.person=w.user_id;
insert WalletTransaction(wallet_id,type,direction,amount,created_at,escrow_id) select w.wallet_id,x.kind,'Credit',x.amount,sysdatetime(),x.id from @credits x join Wallet w on w.user_id=x.person;
update ServiceOrder set order_status='Completed' where order_id in(select ord from @payment);
update m set stage_status='Approved' from Milestone m join @payment p on m.contract_id=p.ct and m.stage_no=p.stage;
insert Ruling(ruling_no,dispute_id,admin_id,ruled_at,notes,client_refund_pct) values(1,@arg_dispute_id,@arg_aid,sysdatetime(),@arg_f_notes,@arg_f_client_refund_pct);
update Dispute set status='Resolved',resolved_at=sysdatetime(),admin_id=@arg_aid where dispute_id=@arg_dispute_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 126. Money | Wallet
DECLARE @arg_uid int=1;
select wallet_id,available_bal,pending_bal from Wallet where user_id=@arg_uid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 127. Money | Wallet/Deposit
DECLARE @arg_wallet_id int=1;
DECLARE @arg_f_amount decimal(18,2)=10.00;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 declare @ref varchar(36)=convert(varchar(36),newid());
insert GatewayRequest(wallet_id,idempotency_key,purpose,gateway_ref,status) values(@arg_wallet_id,@ref,'Deposit',@ref,'Succeeded');
declare @req int=scope_identity();
insert GatewayEvent(request_id,gateway_event_id,verified,result) values(@req,@ref,1,'Succeeded');
update Wallet set available_bal=available_bal+@arg_f_amount where wallet_id=@arg_wallet_id;
insert WalletTransaction(wallet_id,type,direction,amount,created_at,request_id) values(@arg_wallet_id,'Deposit','Credit',@arg_f_amount,sysdatetime(),@req)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 128. Money | Wallet/Withdraw
DECLARE @arg_f_method_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_f_amount decimal(18,2)=10.00;
DECLARE @arg_wallet_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if not exists(select 1 from PaymentMethod where method_id=@arg_f_method_id and user_id=@arg_uid) throw 50000,'Add a payment method',1;
update Wallet set available_bal=available_bal-@arg_f_amount where wallet_id=@arg_wallet_id and available_bal>=@arg_f_amount;
if @@rowcount=0 throw 50000,'Insufficient balance',1;
insert Withdrawal(wallet_id,method_id,amount,status) values(@arg_wallet_id,@arg_f_method_id,@arg_f_amount,'Completed');
declare @wd int=scope_identity();
insert WalletTransaction(wallet_id,type,direction,amount,created_at,withdrawal_id) values(@arg_wallet_id,'Withdrawal','Debit',@arg_f_amount,sysdatetime(),@wd)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 129. Money | Payment methods
DECLARE @arg_uid int=1;
select method_id,type from PaymentMethod where user_id=@arg_uid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 130. Money | Payment methods/Add demo method
DECLARE @arg_uid int=1;
DECLARE @arg_f_type nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert PaymentMethod(user_id,type,token) values(@arg_uid,@arg_f_type,concat('demo-',newid()))
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 131. Money | Payment methods/Delete
DECLARE @arg_method_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete PaymentMethod where method_id=@arg_method_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 132. Money | Transactions
DECLARE @arg_uid int=1;
DECLARE @arg_billing int=1;
select t.* from WalletTransaction t join Wallet w on t.wallet_id=w.wallet_id where w.user_id=@arg_uid or @arg_billing=1 order by txn_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 133. Money | Escrow
DECLARE @arg_uid int=1;
DECLARE @arg_billing int=1;
select e.*,i.number invoice,r.amount refund,r.client_fee_returned,r.reason from Escrow e left join Invoice i on e.escrow_id=i.escrow_id left join Refund r on e.escrow_id=r.escrow_id where @arg_uid in(payer_id,payee_id) or @arg_billing=1 order by e.escrow_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 134. Money | Escrow/Refund
DECLARE @arg_escrow_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_f_reason nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 declare @payment table(id int,buyer int,seller int,back decimal(18,2),fee decimal(18,2),net decimal(18,2),ord int,ct int,stage int);
insert @payment select e.escrow_id,e.payer_id,e.payee_id,round(e.base_amount*x.frac,2),round(e.client_fee*x.frac,2),
(e.base_amount-e.commission)-round((e.base_amount-e.commission)*x.frac,2),e.order_id,e.contract_id,e.stage_no
from Escrow e left join WorkWeek w on e.week_id=w.week_id cross apply(select 1.0 frac)x where e.status='Held' and (e.escrow_id=@arg_escrow_id and not exists(select 1 from Dispute d where (d.order_id=e.order_id or d.contract_id=coalesce(e.contract_id,w.contract_id)) and d.status='Open'));
if not exists(select 1 from @payment) throw 50000,'No eligible held funds',1;
update e set status=case when p.back=e.base_amount then 'Refunded' else 'Released' end,released_by=@arg_uid from Escrow e join @payment p on e.escrow_id=p.id;
insert Refund(escrow_id,amount,client_fee_returned,reason) select id,back,fee,@arg_f_reason from @payment where back>0;
declare @credits table(id int,person int,amount decimal(18,2),kind varchar(20));
insert @credits select id,buyer,back+fee,'Refund' from @payment where back+fee>0 union all select id,seller,net,'Release' from @payment where net>0;
update w set available_bal=available_bal+v.total from Wallet w join (select person,sum(amount) total from @credits group by person)v on v.person=w.user_id;
insert WalletTransaction(wallet_id,type,direction,amount,created_at,escrow_id) select w.wallet_id,x.kind,'Credit',x.amount,sysdatetime(),x.id from @credits x join Wallet w on w.user_id=x.person;
update ServiceOrder set order_status='Completed' where order_id in(select ord from @payment);
update m set stage_status='Approved' from Milestone m join @payment p on m.contract_id=p.ct and m.stage_no=p.stage;
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 135. Explore | Talent/Message
DECLARE @arg_uid int=1;
DECLARE @arg_owner int=41;
DECLARE @arg_f_subject nvarchar(180)=N'Example';
DECLARE @arg_f_body nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if exists(select 1 from UserBlock where (blocker_id=@arg_uid and blocked_id=@arg_owner) or (blocker_id=@arg_owner and blocked_id=@arg_uid)) throw 50000,'Contact blocked',1;insert Conversation(title,is_group,created_at) values(@arg_f_subject,0,sysdatetime());
 declare @chat int=scope_identity();
 insert ConversationParticipant(conversation_id,user_id,joined_at) values(@chat,@arg_uid,sysdatetime()),(@chat,@arg_owner,sysdatetime());
 insert Message(conversation_id,sender_id,body,sent_at) values(@chat,@arg_uid,@arg_f_body,sysdatetime());;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'New message in Inbox.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 136. Explore | Jobs/Message
DECLARE @arg_uid int=1;
DECLARE @arg_owner int=41;
DECLARE @arg_f_subject nvarchar(180)=N'Example';
DECLARE @arg_f_body nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if exists(select 1 from UserBlock where (blocker_id=@arg_uid and blocked_id=@arg_owner) or (blocker_id=@arg_owner and blocked_id=@arg_uid)) throw 50000,'Contact blocked',1;insert Conversation(title,is_group,created_at) values(@arg_f_subject,0,sysdatetime());
 declare @chat int=scope_identity();
 insert ConversationParticipant(conversation_id,user_id,joined_at) values(@chat,@arg_uid,sysdatetime()),(@chat,@arg_owner,sysdatetime());
 insert Message(conversation_id,sender_id,body,sent_at) values(@chat,@arg_uid,@arg_f_body,sysdatetime());;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'New message in Inbox.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 137. Explore | Services/Message
DECLARE @arg_uid int=1;
DECLARE @arg_owner int=41;
DECLARE @arg_f_subject nvarchar(180)=N'Example';
DECLARE @arg_f_body nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if exists(select 1 from UserBlock where (blocker_id=@arg_uid and blocked_id=@arg_owner) or (blocker_id=@arg_owner and blocked_id=@arg_uid)) throw 50000,'Contact blocked',1;insert Conversation(title,is_group,created_at) values(@arg_f_subject,0,sysdatetime());
 declare @chat int=scope_identity();
 insert ConversationParticipant(conversation_id,user_id,joined_at) values(@chat,@arg_uid,sysdatetime()),(@chat,@arg_owner,sysdatetime());
 insert Message(conversation_id,sender_id,body,sent_at) values(@chat,@arg_uid,@arg_f_body,sysdatetime());;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'New message in Inbox.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 138. Work | Proposals/Message
DECLARE @arg_uid int=1;
DECLARE @arg_owner int=41;
DECLARE @arg_f_subject nvarchar(180)=N'Example';
DECLARE @arg_f_body nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if exists(select 1 from UserBlock where (blocker_id=@arg_uid and blocked_id=@arg_owner) or (blocker_id=@arg_owner and blocked_id=@arg_uid)) throw 50000,'Contact blocked',1;insert Conversation(title,is_group,created_at) values(@arg_f_subject,0,sysdatetime());
 declare @chat int=scope_identity();
 insert ConversationParticipant(conversation_id,user_id,joined_at) values(@chat,@arg_uid,sysdatetime()),(@chat,@arg_owner,sysdatetime());
 insert Message(conversation_id,sender_id,body,sent_at) values(@chat,@arg_uid,@arg_f_body,sysdatetime());;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'New message in Inbox.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 139. Work | Contracts/Message
DECLARE @arg_uid int=1;
DECLARE @arg_owner int=41;
DECLARE @arg_f_subject nvarchar(180)=N'Example';
DECLARE @arg_f_body nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if exists(select 1 from UserBlock where (blocker_id=@arg_uid and blocked_id=@arg_owner) or (blocker_id=@arg_owner and blocked_id=@arg_uid)) throw 50000,'Contact blocked',1;insert Conversation(title,is_group,created_at) values(@arg_f_subject,0,sysdatetime());
 declare @chat int=scope_identity();
 insert ConversationParticipant(conversation_id,user_id,joined_at) values(@chat,@arg_uid,sysdatetime()),(@chat,@arg_owner,sysdatetime());
 insert Message(conversation_id,sender_id,body,sent_at) values(@chat,@arg_uid,@arg_f_body,sysdatetime());;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'New message in Inbox.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 140. Work | Orders/Message
DECLARE @arg_uid int=1;
DECLARE @arg_owner int=41;
DECLARE @arg_f_subject nvarchar(180)=N'Example';
DECLARE @arg_f_body nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if exists(select 1 from UserBlock where (blocker_id=@arg_uid and blocked_id=@arg_owner) or (blocker_id=@arg_owner and blocked_id=@arg_uid)) throw 50000,'Contact blocked',1;insert Conversation(title,is_group,created_at) values(@arg_f_subject,0,sysdatetime());
 declare @chat int=scope_identity();
 insert ConversationParticipant(conversation_id,user_id,joined_at) values(@chat,@arg_uid,sysdatetime()),(@chat,@arg_owner,sysdatetime());
 insert Message(conversation_id,sender_id,body,sent_at) values(@chat,@arg_uid,@arg_f_body,sysdatetime());;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'New message in Inbox.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 141. Work | Offers/Message
DECLARE @arg_uid int=1;
DECLARE @arg_owner int=41;
DECLARE @arg_f_subject nvarchar(180)=N'Example';
DECLARE @arg_f_body nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if exists(select 1 from UserBlock where (blocker_id=@arg_uid and blocked_id=@arg_owner) or (blocker_id=@arg_owner and blocked_id=@arg_uid)) throw 50000,'Contact blocked',1;insert Conversation(title,is_group,created_at) values(@arg_f_subject,0,sysdatetime());
 declare @chat int=scope_identity();
 insert ConversationParticipant(conversation_id,user_id,joined_at) values(@chat,@arg_uid,sysdatetime()),(@chat,@arg_owner,sysdatetime());
 insert Message(conversation_id,sender_id,body,sent_at) values(@chat,@arg_uid,@arg_f_body,sysdatetime());;insert Notification(user_id,type,content,created_at) select @arg_owner,'DownWork',N'New message in Inbox.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_owner and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 142. Connect | Inbox
DECLARE @arg_uid int=1;
select c.*,cp.archived_at,(select string_agg(display_name,', ') from ConversationParticipant p join [User] u on u.user_id=p.user_id where p.conversation_id=c.conversation_id and p.user_id<>@arg_uid) people,
(select max(sent_at) from Message where conversation_id=c.conversation_id) latest from Conversation c join ConversationParticipant cp on cp.conversation_id=c.conversation_id where cp.user_id=@arg_uid order by latest desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 143. System | Thread
DECLARE @arg_conversation_id int=1;
select m.*,u.display_name,(select string_agg(file_url,' ') from MessageAttachment where message_id=m.message_id) attachments from Message m join [User] u on u.user_id=m.sender_id where conversation_id=@arg_conversation_id order by message_id
GO

-- 144. Connect | Inbox/Reply
DECLARE @arg_uid int=1;
DECLARE @arg_conversation_id int=1;
DECLARE @arg_f_body nvarchar(180)=N'Example';
DECLARE @arg_f_file_url nvarchar(180)=N'https://example.org/';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if exists(select 1 from ConversationParticipant p join UserBlock b on (b.blocker_id=p.user_id and b.blocked_id=@arg_uid) or (b.blocked_id=p.user_id and b.blocker_id=@arg_uid) where p.conversation_id=@arg_conversation_id) throw 50000,'Contact blocked',1;
insert Message(conversation_id,sender_id,body,sent_at) values(@arg_conversation_id,@arg_uid,@arg_f_body,sysdatetime());
declare @msg int=scope_identity();
if @arg_f_file_url is not null insert MessageAttachment(attachment_no,message_id,file_name,file_url) values(1,@msg,'Link',@arg_f_file_url);
insert Notification(user_id,type,content,created_at) select user_id,'Message','New reply in Inbox',sysdatetime() from ConversationParticipant cp where conversation_id=@arg_conversation_id and user_id<>@arg_uid and not exists(select 1 from NotificationPreference np where np.user_id=cp.user_id and np.type='Message' and np.channel='Web' and np.enabled=0)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 145. Connect | Inbox/Schedule meeting
DECLARE @arg_conversation_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_f_starts_at datetime2='20270101 12:00';
DECLARE @arg_f_ends_at datetime2='20270101 13:00';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Meeting(conversation_id,scheduled_by,starts_at,ends_at) values(@arg_conversation_id,@arg_uid,@arg_f_starts_at,@arg_f_ends_at)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 146. Connect | Inbox/Toggle archive
DECLARE @arg_conversation_id int=1;
DECLARE @arg_uid int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update ConversationParticipant set archived_at=case when archived_at is null then sysdatetime() end where conversation_id=@arg_conversation_id and user_id=@arg_uid
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 147. Connect | Meetings
DECLARE @arg_uid int=1;
select m.*,c.title from Meeting m join Conversation c on m.conversation_id=c.conversation_id join ConversationParticipant cp on cp.conversation_id=c.conversation_id where cp.user_id=@arg_uid order by starts_at desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 148. Connect | Meetings/Cancel meeting
DECLARE @arg_meeting_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete Meeting where meeting_id=@arg_meeting_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 149. Connect | Notifications
DECLARE @arg_uid int=1;
select * from Notification where user_id=@arg_uid order by notification_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 150. Connect | Notifications/Mark read
DECLARE @arg_notification_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Notification set read_at=sysdatetime() where notification_id=@arg_notification_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 151. Connect | Notifications/Read all
DECLARE @arg_uid int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Notification set read_at=sysdatetime() where user_id=@arg_uid and read_at is null
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 152. Account | Preferences
DECLARE @arg_uid int=1;
select * from NotificationPreference where user_id=@arg_uid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 153. Account | Preferences/New preference
DECLARE @arg_uid int=1;
DECLARE @arg_f_type nvarchar(180)=N'Example';
DECLARE @arg_f_channel nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert NotificationPreference(user_id,type,channel,enabled) values(@arg_uid,@arg_f_type,@arg_f_channel,1)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 154. Account | Preferences/Toggle
DECLARE @arg_uid int=1;
DECLARE @arg_type nvarchar(180)=N'Example';
DECLARE @arg_channel nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update NotificationPreference set enabled=1-enabled where user_id=@arg_uid and type=@arg_type and channel=@arg_channel
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 155. Explore | Talent/Block
DECLARE @arg_uid int=1;
DECLARE @arg_owner int=41;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert UserBlock(blocker_id,blocked_id,created_at) values(@arg_uid,@arg_owner,sysdatetime())
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 156. Account | Blocked
DECLARE @arg_uid int=1;
select blocked_id,display_name from UserBlock join [User] on blocked_id=user_id where blocker_id=@arg_uid OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 157. Account | Blocked/Unblock
DECLARE @arg_uid int=1;
DECLARE @arg_blocked_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete UserBlock where blocker_id=@arg_uid and blocked_id=@arg_blocked_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 158. Explore | Jobs/Report
DECLARE @arg_uid int=1;
DECLARE @arg_job_id int=121;
DECLARE @arg_f_reason nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Report(filed_by,job_id,reason,status,created_at) values(@arg_uid,@arg_job_id,@arg_f_reason,'Open',sysdatetime())
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 159. Explore | Services/Report
DECLARE @arg_uid int=1;
DECLARE @arg_service_id int=1;
DECLARE @arg_f_reason nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Report(filed_by,service_id,reason,status,created_at) values(@arg_uid,@arg_service_id,@arg_f_reason,'Open',sysdatetime())
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 160. Explore | Reviews/Report
DECLARE @arg_uid int=1;
DECLARE @arg_review_id int=1;
DECLARE @arg_f_reason nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Report(filed_by,review_id,reason,status,created_at) values(@arg_uid,@arg_review_id,@arg_f_reason,'Open',sysdatetime())
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 161. Explore | Talent/Report
DECLARE @arg_uid int=1;
DECLARE @arg_user_id int=1;
DECLARE @arg_f_reason nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Report(filed_by,user_id,reason,status,created_at) values(@arg_uid,@arg_user_id,@arg_f_reason,'Open',sysdatetime())
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 162. Support | Reports
DECLARE @arg_uid int=1;
DECLARE @arg_reports int=1;
select * from Report where filed_by=@arg_uid or @arg_reports=1 order by report_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 163. Support | Reports/Moderate
DECLARE @arg_aid int=161;
DECLARE @arg_f_action_taken nvarchar(180)=N'Example';
DECLARE @arg_report_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert ModerationCase(admin_id,status) values(@arg_aid,'Resolved');
declare @case int=scope_identity();
update Report set case_id=@case,admin_id=@arg_aid,status='Resolved',handled_at=sysdatetime(),action_taken=@arg_f_action_taken where report_id=@arg_report_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 164. Manage | Members
select u.user_id,u.display_name,u.email,u.city,u.country,u.status,u.created_at,a.admin_id from [User] u left join Admin a on u.user_id=a.user_id order by u.user_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 165. Manage | Members/Toggle suspension
DECLARE @arg_user_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update [User] set status=case when status='Active' then 'Suspended' else 'Active' end where user_id=@arg_user_id and not exists(select 1 from Admin where user_id=@arg_user_id)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 166. Manage | Members/Warn
DECLARE @arg_aid int=161;
DECLARE @arg_user_id int=1;
DECLARE @arg_f_reason nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Warning(admin_id,user_id,reason,issued_at) values(@arg_aid,@arg_user_id,@arg_f_reason,sysdatetime());insert Notification(user_id,type,content,created_at) select @arg_user_id,'DownWork',N'A warning was issued. See Warnings.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_user_id and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 167. Support | Warnings
DECLARE @arg_uid int=1;
DECLARE @arg_manage int=1;
select * from Warning where user_id=@arg_uid or @arg_manage=1 order by warning_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 168. Account | Verification
DECLARE @arg_uid int=1;
DECLARE @arg_manage int=1;
select * from VerificationRequest where user_id=@arg_uid or @arg_manage=1 order by request_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 169. Account | Verification/Request verification
DECLARE @arg_uid int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert VerificationRequest(user_id,status,requested_at) values(@arg_uid,'Pending',sysdatetime())
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 170. Account | Verification/Approved
DECLARE @arg_aid int=161;
DECLARE @arg_request_id int=1;
DECLARE @arg_user_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update VerificationRequest set status='Approved',reviewed_by=@arg_aid,reviewed_at=sysdatetime() where request_id=@arg_request_id;insert Notification(user_id,type,content,created_at) select @arg_user_id,'DownWork',N'Verification decision available.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_user_id and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 171. Account | Verification/Declined
DECLARE @arg_aid int=161;
DECLARE @arg_request_id int=1;
DECLARE @arg_user_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update VerificationRequest set status='Declined',reviewed_by=@arg_aid,reviewed_at=sysdatetime() where request_id=@arg_request_id;insert Notification(user_id,type,content,created_at) select @arg_user_id,'DownWork',N'Verification decision available.',sysdatetime() where not exists(select 1 from NotificationPreference where user_id=@arg_user_id and type='DownWork' and channel='Web' and enabled=0);
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 172. Connect | Announcements
select * from Announcement order by announcement_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 173. Connect | Announcements/Publish
DECLARE @arg_aid int=161;
DECLARE @arg_f_title nvarchar(180)=N'Example';
DECLARE @arg_f_body nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Announcement(admin_id,title,body,published_at) values(@arg_aid,@arg_f_title,@arg_f_body,sysdatetime());
declare @news int=scope_identity();
insert Notification(user_id,type,content,created_at,announcement_id) select user_id,'Announcement',@arg_f_title,sysdatetime(),@news from [User] u where status='Active' and not exists(select 1 from NotificationPreference np where np.user_id=u.user_id and np.type='Announcement' and np.channel='Web' and np.enabled=0)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 174. Manage | Settings
select * from PlatformConfig OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 175. Manage | Settings/Edit
DECLARE @arg_f_value nvarchar(180)=N'Example';
DECLARE @arg_aid int=161;
DECLARE @arg_config_key nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update PlatformConfig set value=@arg_f_value,admin_id=@arg_aid where config_key=@arg_config_key
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 176. Manage | Fees
select * from FeeRate order by rate_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 177. Manage | Fees/Set fee
DECLARE @arg_uid int=1;
DECLARE @arg_f_fee_type nvarchar(180)=N'Commission';
DECLARE @arg_f_percentage decimal(18,2)=10.00;
DECLARE @arg_f_effective_from date='20270101';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert FeeRate(set_by,fee_type,percentage,effective_from) values(@arg_uid,@arg_f_fee_type,@arg_f_percentage,@arg_f_effective_from)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 178. Manage | Keywords
select * from ProhibitedKeyword order by keyword_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 179. Manage | Keywords/Add keyword
DECLARE @arg_aid int=161;
DECLARE @arg_f_word nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert ProhibitedKeyword(admin_id,word) values(@arg_aid,@arg_f_word)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 180. Manage | Keywords/Delete
DECLARE @arg_keyword_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete ProhibitedKeyword where keyword_id=@arg_keyword_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 181. Manage | Templates
select * from NotificationTemplate order by template_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 182. Manage | Templates/Create template
DECLARE @arg_aid int=161;
DECLARE @arg_f_name nvarchar(180)=N'Example';
DECLARE @arg_f_body nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert NotificationTemplate(admin_id,name,body) values(@arg_aid,@arg_f_name,@arg_f_body)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 183. Manage | Templates/Edit
DECLARE @arg_f_name nvarchar(180)=N'Example';
DECLARE @arg_f_body nvarchar(180)=N'Example';
DECLARE @arg_aid int=161;
DECLARE @arg_template_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update NotificationTemplate set name=@arg_f_name,body=@arg_f_body,admin_id=@arg_aid where template_id=@arg_template_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 184. Manage | Audit
select * from AuditLog order by log_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 185. System | Audit action
DECLARE @arg_aid int=161;
DECLARE @arg_action nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert AuditLog(admin_id,action_type,logged_at) values(@arg_aid,@arg_action,sysdatetime())
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 186. Manage | Statistics
select (select count(*) from [User]) members,(select count(*) from Contract) contracts,(select count(*) from ServiceOrder) orders,(select count(*) from Report where status='Open') open_reports,(select sum(base_amount) from Escrow where status='Held') held_usd OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 187. Home | Dashboard
DECLARE @arg_cid int=1;
DECLARE @arg_fid int=41;
DECLARE @arg_uid int=1;
select (select count(*) from Job where client_id=@arg_cid) postings,(select count(*) from Proposal p join Job j on p.job_id=j.job_id where j.client_id=@arg_cid or p.freelancer_id=@arg_fid) proposals,
(select count(*) from Contract c join Negotiation n on n.negotiation_id=c.negotiation_id where @arg_uid in(n.client_id,n.freelancer_id) and contract_status='Active') active_contracts,
(select count(*) from ServiceOrder o join Package p on o.package_id=p.package_id join Service s on p.service_id=s.service_id where @arg_uid in(o.buyer_id,s.seller_id) and order_status='In progress') active_orders,
(select count(*) from SavedJob where freelancer_id=@arg_fid) saved_jobs OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 188. System | Record contract activity
DECLARE @arg_contract_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_action nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert ContractEvent(contract_id,actor_id,event_type,details,occurred_at) values(@arg_contract_id,@arg_uid,'Update',@arg_action,sysdatetime())
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 189. Work | My postings/Attach link
DECLARE @arg_job_id int=121;
DECLARE @arg_f_file_name nvarchar(180)=N'Example';
DECLARE @arg_f_file_url nvarchar(180)=N'https://example.org/';
DECLARE @arg_f_file_type nvarchar(180)=N'Example';
DECLARE @arg_f_file_size_bytes int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert JobAttachment(job_id,attachment_no,file_name,file_url,file_type,file_size_bytes,uploaded_at) select @arg_job_id,isnull(max(attachment_no),0)+1,@arg_f_file_name,@arg_f_file_url,@arg_f_file_type,@arg_f_file_size_bytes,sysdatetime() from JobAttachment where job_id=@arg_job_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 190. System | My postings details / Files
DECLARE @arg_job_id int=121;
select * from JobAttachment where job_id=@arg_job_id
GO

-- 191. Work | My postings/Remove link
DECLARE @arg_job_id int=121;
DECLARE @arg_f_attachment_no int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete JobAttachment where job_id=@arg_job_id and attachment_no=@arg_f_attachment_no
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 192. Work | Proposals/Attach link
DECLARE @arg_proposal_id int=1;
DECLARE @arg_f_file_name nvarchar(180)=N'Example';
DECLARE @arg_f_file_url nvarchar(180)=N'https://example.org/';
DECLARE @arg_f_file_type nvarchar(180)=N'Example';
DECLARE @arg_f_file_size_bytes int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert ProposalAttachment(proposal_id,attachment_no,file_name,file_url,file_type,file_size_bytes,uploaded_at) select @arg_proposal_id,isnull(max(attachment_no),0)+1,@arg_f_file_name,@arg_f_file_url,@arg_f_file_type,@arg_f_file_size_bytes,sysdatetime() from ProposalAttachment where proposal_id=@arg_proposal_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 193. System | Proposals details / Files
DECLARE @arg_proposal_id int=1;
select * from ProposalAttachment where proposal_id=@arg_proposal_id
GO

-- 194. Work | Proposals/Remove link
DECLARE @arg_proposal_id int=1;
DECLARE @arg_f_attachment_no int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete ProposalAttachment where proposal_id=@arg_proposal_id and attachment_no=@arg_f_attachment_no
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 195. Work | Deliveries/Attach link
DECLARE @arg_submission_id int=1;
DECLARE @arg_f_kind nvarchar(180)=N'Example';
DECLARE @arg_f_file_url nvarchar(180)=N'https://example.org/';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert SubmissionAttachment(submission_id,attachment_no,kind,location) select @arg_submission_id,isnull(max(attachment_no),0)+1,@arg_f_kind,@arg_f_file_url from SubmissionAttachment where submission_id=@arg_submission_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 196. System | Deliveries details / Files
DECLARE @arg_submission_id int=1;
select * from SubmissionAttachment where submission_id=@arg_submission_id
GO

-- 197. Work | Deliveries/Remove link
DECLARE @arg_submission_id int=1;
DECLARE @arg_f_attachment_no int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete SubmissionAttachment where submission_id=@arg_submission_id and attachment_no=@arg_f_attachment_no
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 198. System | Jobs details / Files
DECLARE @arg_job_id int=121;
select * from JobAttachment where job_id=@arg_job_id
GO

-- 199. System | Jobs details / About the client
DECLARE @arg_client_id int=1;
select u.display_name,c.industry,p.company_name,p.description from ClientProfile c join [User] u on u.user_id=c.user_id left join CompanyProfile p on p.client_id=c.client_id where c.client_id=@arg_client_id
GO

-- 200. System | Saved jobs details / Files
DECLARE @arg_job_id int=121;
select * from JobAttachment where job_id=@arg_job_id
GO

-- 201. System | Saved jobs details / About the client
DECLARE @arg_client_id int=1;
select u.display_name,c.industry,p.company_name,p.description from ClientProfile c join [User] u on u.user_id=c.user_id left join CompanyProfile p on p.client_id=c.client_id where c.client_id=@arg_client_id
GO

-- 202. System | Proposals details / Highlights
DECLARE @arg_proposal_id int=1;
select p.* from ProposalHighlight h join PortfolioItem p on h.freelancer_id=p.freelancer_id and h.item_no=p.item_no where h.proposal_id=@arg_proposal_id
GO

-- 203. Work | Proposals/Highlight work
DECLARE @arg_proposal_id int=1;
DECLARE @arg_fid int=41;
DECLARE @arg_f_item_no int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert ProposalHighlight(proposal_id,freelancer_id,item_no) values(@arg_proposal_id,@arg_fid,@arg_f_item_no)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 204. Work | Proposals/Remove highlight
DECLARE @arg_proposal_id int=1;
DECLARE @arg_fid int=41;
DECLARE @arg_f_item_no int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete ProposalHighlight where proposal_id=@arg_proposal_id and freelancer_id=@arg_fid and item_no=@arg_f_item_no
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 205. Work | Proposals/Edit proposal
DECLARE @arg_f_cover_letter nvarchar(180)=N'Example';
DECLARE @arg_f_bid_amount decimal(18,2)=10.00;
DECLARE @arg_f_delivery_days int=1;
DECLARE @arg_proposal_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Proposal set cover_letter=@arg_f_cover_letter,bid_amount=@arg_f_bid_amount,delivery_days=@arg_f_delivery_days where proposal_id=@arg_proposal_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 206. Work | My postings/Remove skill
DECLARE @arg_job_id int=121;
DECLARE @arg_f_skill_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete JobSkill where job_id=@arg_job_id and skill_id=@arg_f_skill_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 207. Work | My postings/Reopen
DECLARE @arg_job_id int=121;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Job set job_status='Open' where job_id=@arg_job_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 208. Account | My Skills/Edit proficiency
DECLARE @arg_f_proficiency_level nvarchar(180)=N'Example';
DECLARE @arg_fid int=41;
DECLARE @arg_skill_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update FreelancerSkill set proficiency_level=@arg_f_proficiency_level where freelancer_id=@arg_fid and skill_id=@arg_skill_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 209. Work | Lists/Rename
DECLARE @arg_f_name nvarchar(180)=N'Example';
DECLARE @arg_list_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update TalentList set name=@arg_f_name where list_id=@arg_list_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 210. Work | Lists/Delete
DECLARE @arg_list_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete TalentListMember where list_id=@arg_list_id;delete TalentList where list_id=@arg_list_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 211. Explore | FAQs/Edit FAQ
DECLARE @arg_f_question nvarchar(180)=N'Example';
DECLARE @arg_f_answer nvarchar(180)=N'Example';
DECLARE @arg_faq_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update FAQ set question=@arg_f_question,answer=@arg_f_answer where faq_id=@arg_faq_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 212. Work | Searches/Edit search
DECLARE @arg_f_query_text nvarchar(180)=N'Example';
DECLARE @arg_search_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update SavedSearch set query_text=@arg_f_query_text where search_id=@arg_search_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 213. Connect | Meetings/Reschedule
DECLARE @arg_f_starts_at datetime2='20270101 12:00';
DECLARE @arg_f_ends_at datetime2='20270101 13:00';
DECLARE @arg_meeting_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Meeting set starts_at=@arg_f_starts_at,ends_at=@arg_f_ends_at where meeting_id=@arg_meeting_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 214. Connect | Inbox/Report message
DECLARE @arg_f_message_id int=1;
DECLARE @arg_conversation_id int=1;
DECLARE @arg_uid int=1;
DECLARE @arg_f_reason nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if not exists(select 1 from Message where message_id=@arg_f_message_id and conversation_id=@arg_conversation_id and sender_id<>@arg_uid) throw 50000,'Select a received message from this thread',1;
insert Report(filed_by,message_id,reason,status,created_at) values(@arg_uid,@arg_f_message_id,@arg_f_reason,'Open',sysdatetime())
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 215. Connect | Inbox/Block member
DECLARE @arg_f_member_id int=1;
DECLARE @arg_conversation_id int=1;
DECLARE @arg_uid int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if not exists(select 1 from ConversationParticipant where user_id=@arg_f_member_id and conversation_id=@arg_conversation_id) throw 50000,'Choose a member of this thread',1;
insert UserBlock(blocker_id,blocked_id,created_at) values(@arg_uid,@arg_f_member_id,sysdatetime())
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 216. System | Inbox details / Members
DECLARE @arg_conversation_id int=1;
select p.user_id,u.display_name from ConversationParticipant p join [User] u on u.user_id=p.user_id where p.conversation_id=@arg_conversation_id
GO

-- 217. System | Contracts details / Activity
DECLARE @arg_contract_id int=1;
select * from ContractEvent where contract_id=@arg_contract_id order by event_id desc
GO

-- 218. System | Offers details / Versions
DECLARE @arg_negotiation_id int=1;
select * from Offer where negotiation_id=@arg_negotiation_id order by version_no desc
GO

-- 219. System | Offers details / Stages
DECLARE @arg_negotiation_id int=1;
DECLARE @arg_version_no int=1;
select * from OfferStage where negotiation_id=@arg_negotiation_id and version_no=@arg_version_no
GO

-- 220. System | Wallet details / Withdrawals
DECLARE @arg_wallet_id int=1;
select * from Withdrawal where wallet_id=@arg_wallet_id order by withdrawal_id desc
GO

-- 221. System | Wallet details / Gateway history
DECLARE @arg_wallet_id int=1;
select g.purpose,g.gateway_ref,g.status,e.verified,e.result from GatewayRequest g left join GatewayEvent e on g.request_id=e.request_id where wallet_id=@arg_wallet_id
GO

-- 222. System | Reports details / Case
DECLARE @arg_case_id int=1;
select m.*,p.word from ModerationCase m left join CaseKeyword ck on m.case_id=ck.case_id left join ProhibitedKeyword p on ck.keyword_id=p.keyword_id where m.case_id=@arg_case_id
GO

-- 223. Support | Reports/Tag keyword
DECLARE @arg_case_id int=1;
DECLARE @arg_f_keyword_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert CaseKeyword(case_id,keyword_id) values(@arg_case_id,@arg_f_keyword_id)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 224. Manage | Administrators
select a.admin_id,a.user_id,u.display_name,a.status,r.role_name,a.owner_id,o.email owner_email,
(select string_agg(p.perm_key,', ') from Permission p join AdminRolePermission ap on ap.perm_id=p.perm_id where ap.role_id=r.role_id) privileges
from Admin a join [User] u on u.user_id=a.user_id join AdminRole r on a.role_id=r.role_id left join Owner o on o.owner_id=a.owner_id OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 225. Manage | Administrators/Assign role
DECLARE @arg_f_admin_role_id int=1;
DECLARE @arg_admin_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Admin set role_id=@arg_f_admin_role_id where admin_id=@arg_admin_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 226. System | Admin roles
select role_id id,role_name name from AdminRole
GO

-- 227. System | Portfolio choices
DECLARE @arg_fid int=41;
select item_no id,title name from PortfolioItem where freelancer_id=@arg_fid
GO

-- 228. System | Keyword choices
select keyword_id id,word name from ProhibitedKeyword
GO

-- 229. Manage | Listing moderation
select 'Job' kind,job_id record_id,title,job_status status from Job union all select 'Service',service_id,title,listing_status from Service order by record_id desc OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 230. Manage | Listing moderation/Hide listing
DECLARE @arg_kind nvarchar(180)=N'Example';
DECLARE @arg_record_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if @arg_kind='Job' update Job set job_status='Hidden' where job_id=@arg_record_id;
else update Service set listing_status='Hidden' where service_id=@arg_record_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 231. Manage | Listing moderation/Restore listing
DECLARE @arg_kind nvarchar(180)=N'Example';
DECLARE @arg_record_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 if @arg_kind='Job' update Job set job_status='Open' where job_id=@arg_record_id;
else update Service set listing_status='Published' where service_id=@arg_record_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 232. Manage | Skill directory
select * from Skill order by name OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 233. Manage | Skill directory/Create
DECLARE @arg_f_name nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Skill(name) values(@arg_f_name)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 234. Manage | Skill directory/Edit
DECLARE @arg_f_name nvarchar(180)=N'Example';
DECLARE @arg_skill_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Skill set name=@arg_f_name where skill_id=@arg_skill_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 235. Manage | Skill directory/Delete
DECLARE @arg_skill_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete Skill where skill_id=@arg_skill_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 236. Manage | Language directory
select * from Language order by name OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 237. Manage | Language directory/Create
DECLARE @arg_f_name nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Language(name) values(@arg_f_name)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 238. Manage | Language directory/Edit
DECLARE @arg_f_name nvarchar(180)=N'Example';
DECLARE @arg_language_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Language set name=@arg_f_name where language_id=@arg_language_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 239. Manage | Language directory/Delete
DECLARE @arg_language_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete Language where language_id=@arg_language_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 240. Manage | Category directory
select * from Category order by name OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)
GO

-- 241. Manage | Category directory/Create
DECLARE @arg_f_name nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 insert Category(name) values(@arg_f_name)
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 242. Manage | Category directory/Edit
DECLARE @arg_f_name nvarchar(180)=N'Example';
DECLARE @arg_category_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Category set name=@arg_f_name where category_id=@arg_category_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 243. Manage | Category directory/Delete
DECLARE @arg_category_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete Category where category_id=@arg_category_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 244. Connect | Announcements/Edit announcement
DECLARE @arg_f_title nvarchar(180)=N'Example';
DECLARE @arg_f_body nvarchar(180)=N'Example';
DECLARE @arg_announcement_id int=1;
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 update Announcement set title=@arg_f_title,body=@arg_f_body where announcement_id=@arg_announcement_id
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 245. Account | Preferences/Delete
DECLARE @arg_uid int=1;
DECLARE @arg_type nvarchar(180)=N'Example';
DECLARE @arg_channel nvarchar(180)=N'Example';
IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 delete NotificationPreference where user_id=@arg_uid and type=@arg_type and channel=@arg_channel
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;
GO

-- 246. System | Public Languages
DECLARE @arg_person int=41;
select l.name from UserLanguage ul join Language l on ul.language_id=l.language_id join FreelancerProfile f on ul.user_id=f.user_id where f.freelancer_id=@arg_person
GO

-- 247. System | Public Skills
DECLARE @arg_person int=41;
select s.name,fs.proficiency_level from FreelancerSkill fs join Skill s on s.skill_id=fs.skill_id where fs.freelancer_id=@arg_person
GO

-- 248. System | Transaction
SET NOCOUNT ON; SET XACT_ABORT ON; SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;
GO
