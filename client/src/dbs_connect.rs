//! DBS Connect role profile.
//!
//! Applied at process start, before the custom client config is read.
//! The role is fixed at build time by a cargo feature:
//!   dbs-connect-end-user   : incoming connections only; sessions are accepted by click.
//!   dbs-connect-technician : outgoing connections only.
//! No server address or key is set here. See PROD_RENDEZVOUS_SERVER in hbb_common.

use hbb_common::config;

pub fn apply() {
    #[cfg(feature = "dbs-connect-end-user")]
    {
        config::HARD_SETTINGS
            .write()
            .unwrap()
            .insert("conn-type".to_owned(), "incoming".to_owned());
        // Click approval: the person at the computer must press Accept.
        // A password alone cannot start the session.
        config::OVERWRITE_SETTINGS
            .write()
            .unwrap()
            .insert("approve-mode".to_owned(), "click".to_owned());
    }
    #[cfg(feature = "dbs-connect-technician")]
    {
        config::HARD_SETTINGS
            .write()
            .unwrap()
            .insert("conn-type".to_owned(), "outgoing".to_owned());
    }
}
