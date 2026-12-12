pub mod pets;
pub mod registration;
pub mod shared_profiles;

use std::sync::Arc;

use async_trait::async_trait;
use uuid::Uuid;

use crate::domain::{Account, Session};

const SESSION_DURATION_SECONDS: i32 = 3600;

#[async_trait]
pub trait AccountRepository: Send + Sync {
    async fn find_by_email(&self, email: &str) -> anyhow::Result<Option<Account>>;
    async fn insert(&self, email: &str, password_hash: &str) -> anyhow::Result<Option<Uuid>>;
}

#[async_trait]
pub trait SessionRepository: Send + Sync {
    async fn find_active_user(&self, token: &str) -> anyhow::Result<Option<Uuid>>;
    async fn save(&self, user_id: Uuid, token_digest: &[u8], expires_in: i32)
        -> anyhow::Result<()>;
}

#[async_trait]
pub trait Credentials: Send + Sync {
    async fn hash(&self, password: String) -> anyhow::Result<String>;
    async fn verify(&self, password: String, hash: Option<String>) -> anyhow::Result<bool>;
    fn generate_token(&self) -> anyhow::Result<(String, [u8; 32])>;
}

#[derive(Debug)]
pub enum LoginError {
    InvalidCredentials,
    Internal(anyhow::Error),
}

impl From<anyhow::Error> for LoginError {
    fn from(error: anyhow::Error) -> Self {
        Self::Internal(error)
    }
}

pub struct Login {
    accounts: Box<dyn AccountRepository>,
    sessions: Box<dyn SessionRepository>,
    credentials: Arc<dyn Credentials>,
}

impl Login {
    pub fn new(
        accounts: impl AccountRepository + 'static,
        sessions: impl SessionRepository + 'static,
        credentials: Arc<dyn Credentials>,
    ) -> Self {
        Self {
            accounts: Box::new(accounts),
            sessions: Box::new(sessions),
            credentials,
        }
    }

    pub async fn execute(&self, email: &str, password: String) -> Result<Session, LoginError> {
        let account = self.accounts.find_by_email(&normalize_email(email)).await?;
        let (user_id, hash) = match account {
            Some(account) => (Some(account.id), Some(account.password_hash)),
            None => (None, None),
        };

        if !self.credentials.verify(password, hash).await? {
            return Err(LoginError::InvalidCredentials);
        }

        let user_id = user_id.ok_or(LoginError::InvalidCredentials)?;
        let (access_token, digest) = self.credentials.generate_token()?;
        self.sessions
            .save(user_id, &digest, SESSION_DURATION_SECONDS)
            .await?;

        Ok(Session {
            access_token,
            expires_in: SESSION_DURATION_SECONDS,
        })
    }
}

pub fn normalize_email(email: &str) -> String {
    email.trim().to_lowercase()
}
