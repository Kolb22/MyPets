use std::sync::Arc;

use crate::domain::RegisteredOwner;

use super::{normalize_email, AccountRepository, Credentials};

pub enum RegisterError {
    InvalidFields(Vec<(&'static str, &'static str)>),
    EmailInUse,
    Internal(anyhow::Error),
}

impl From<anyhow::Error> for RegisterError {
    fn from(error: anyhow::Error) -> Self {
        Self::Internal(error)
    }
}

pub struct Register {
    accounts: Box<dyn AccountRepository>,
    credentials: Arc<dyn Credentials>,
}

impl Register {
    pub fn new(
        accounts: impl AccountRepository + 'static,
        credentials: Arc<dyn Credentials>,
    ) -> Self {
        Self {
            accounts: Box::new(accounts),
            credentials,
        }
    }

    pub async fn execute(
        &self,
        email: &str,
        password: String,
    ) -> Result<RegisteredOwner, RegisterError> {
        let email = normalize_email(email);
        let mut errors = Vec::new();
        if !valid_email(&email) {
            errors.push(("email", "invalid_email"));
        }
        if password.len() > 1024 || password.chars().count() < 12 || password.trim().is_empty() {
            errors.push(("password", "invalid_password"));
        }
        if !errors.is_empty() {
            return Err(RegisterError::InvalidFields(errors));
        }

        let hash = self.credentials.hash(password).await?;
        let id = self
            .accounts
            .insert(&email, &hash)
            .await?
            .ok_or(RegisterError::EmailInUse)?;
        Ok(RegisteredOwner { id, email })
    }
}

fn valid_email(email: &str) -> bool {
    if email.len() > 254 {
        return false;
    }
    let Some((local, domain)) = email.split_once('@') else {
        return false;
    };
    !local.is_empty()
        && local.len() <= 64
        && local.split('.').all(|part| {
            !part.is_empty()
                && part.bytes().all(|byte| {
                    byte.is_ascii_alphanumeric() || b"!#$%&'*+-/=?^_`{|}~".contains(&byte)
                })
        })
        && domain.contains('.')
        && domain.split('.').all(|label| {
            !label.is_empty()
                && label.len() <= 63
                && !label.starts_with('-')
                && !label.ends_with('-')
                && label
                    .bytes()
                    .all(|byte| byte.is_ascii_alphanumeric() || byte == b'-')
        })
}
