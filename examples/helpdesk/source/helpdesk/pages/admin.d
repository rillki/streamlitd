/// Admin: user administration, for the admin role only (`roles:` on its `Page` in app.d).
module helpdesk.pages.admin;

import streamlitd;

void admin(St st)
{
	st.title("Users");
	st.caption("Demo users come from secrets.toml (read-only); people who sign in through SSO or are added here appear below.");
	st.userAdmin();
}
