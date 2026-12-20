interface DbaProvisioningNoticeProps {
  username?: string;
}

/**
 * Mandatory notice explaining that sec.usp_CreateUser inserts only into
 * tbl.USERS and does not provision SQL Server logins, database users, or roles.
 */
export function DbaProvisioningNotice({
  username,
}: DbaProvisioningNoticeProps) {
  return (
    <div className="dba-notice" role="note">
      <div className="dba-notice-title">
        Manual DBA Provisioning Required
        {username ? ` — ${username}` : ""}
      </div>
      <p className="dba-notice-body">
        Creating this application user does not create a SQL Server login. A DBA
        must manually provision the SQL Server login, database user, and
        required role before this account can authenticate.
      </p>
    </div>
  );
}
