'use strict';
/**
 * A provider can receive orders only when:
 *  - provider status is Approved (not Pending/Rejected/Suspended/Blocked)
 *  - the linked user account is Active
 *  - the service is activated (paid the category's top-up price), OR the price is 0, OR admin FREE MODE is on
 * Requires the query to alias Providers as p, Users as u, Categories as c and to pass @free (0/1).
 */
const ELIGIBLE_SQL = `p.Status='Approved' AND u.Status='Active'
  AND (@free=1 OR c.ProviderTopUpPrice=0 OR p.ServiceActiveUntil > SYSUTCDATETIME())`;

module.exports = { ELIGIBLE_SQL };
