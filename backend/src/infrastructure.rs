mod pets;
mod shared_profiles;

use std::sync::Arc;

use anyhow::Context;
use argon2::{
    password_hash::{PasswordHash, PasswordHasher, PasswordVerifier, SaltString},
    Argon2,
};
use async_trait::async_trait;
use rand::{rngs::OsRng, RngCore};
use sha2::{Digest, Sha256};
use sqlx::PgPool;
use tokio::{sync::Semaphore, task::spawn_blocking};
use uuid::Uuid;

use crate::{
    application::{normalize_email, AccountRepository, Credentials, SessionRepository},
    domain::Account,
};

#[derive(Clone)]
pub struct Postgres(pub PgPool);

impl Postgres {
    pub async fn provision_demo_account(
        &self,
        email: &str,
        password: String,
    ) -> anyhow::Result<()> {
        let hash = spawn_blocking(move || hash_password(password)).await??;
        self.insert(&normalize_email(email), &hash).await?;

        Ok(())
    }
}

#[async_trait]
impl AccountRepository for Postgres {
    async fn insert(&self, email: &str, password_hash: &str) -> anyhow::Result<Option<Uuid>> {
        let id = sqlx::query_scalar::<_, Uuid>(
            "INSERT INTO users (id, email, password_hash) VALUES ($1, $2, $3)
             ON CONFLICT (email) DO NOTHING RETURNING id",
        )
        .bind(Uuid::new_v4())
        .bind(email)
        .bind(password_hash)
        .fetch_optional(&self.0)
        .await?;
        Ok(id)
    }

    async fn find_by_email(&self, email: &str) -> anyhow::Result<Option<Account>> {
        let row = sqlx::query_as::<_, (Uuid, String)>(
            "SELECT id, password_hash FROM users WHERE email = $1",
        )
        .bind(email)
        .fetch_optional(&self.0)
        .await?;

        Ok(row.map(|(id, password_hash)| Account { id, password_hash }))
    }
}

#[async_trait]
impl SessionRepository for Postgres {
    async fn find_active_user(&self, token: &str) -> anyhow::Result<Option<Uuid>> {
        let digest = digest_token(token);
        let user_id = sqlx::query_scalar(
            "SELECT user_id FROM access_sessions
             WHERE token_digest = $1 AND expires_at > CURRENT_TIMESTAMP",
        )
        .bind(digest.as_slice())
        .fetch_optional(&self.0)
        .await?;

        Ok(user_id)
    }

    async fn save(
        &self,
        user_id: Uuid,
        token_digest: &[u8],
        expires_in: i32,
    ) -> anyhow::Result<()> {
        sqlx::query(
            "INSERT INTO access_sessions (user_id, token_digest, expires_at)
             VALUES ($1, $2, CURRENT_TIMESTAMP + ($3::int * INTERVAL '1 second'))",
        )
        .bind(user_id)
        .bind(token_digest)
        .bind(expires_in)
        .execute(&self.0)
        .await?;

        Ok(())
    }
}

pub struct Argon2Credentials {
    fallback_hash: String,
    password_work_slots: Arc<Semaphore>,
}

impl Argon2Credentials {
    pub async fn new() -> anyhow::Result<Self> {
        Ok(Self {
            fallback_hash: spawn_blocking(|| hash_password(String::from("fallback"))).await??,
            password_work_slots: Arc::new(Semaphore::new(4)),
        })
    }
}

#[async_trait]
impl Credentials for Argon2Credentials {
    async fn hash(&self, password: String) -> anyhow::Result<String> {
        let permit = self.password_work_slots.clone().acquire_owned().await?;
        spawn_blocking(move || {
            // A request timeout cannot cancel work that already started on this thread.
            let _permit = permit;
            hash_password(password)
        })
        .await?
    }

    async fn verify(&self, password: String, hash: Option<String>) -> anyhow::Result<bool> {
        let hash = hash.unwrap_or_else(|| self.fallback_hash.clone());
        let permit = self.password_work_slots.clone().acquire_owned().await?;
        spawn_blocking(move || {
            let _permit = permit;
            let hash = PasswordHash::new(&hash).context("Invalid stored password hash")?;
            match Argon2::default().verify_password(password.as_bytes(), &hash) {
                Ok(()) => Ok(true),
                Err(argon2::password_hash::Error::Password) => Ok(false),
                Err(error) => Err(error.into()),
            }
        })
        .await?
    }

    fn generate_token(&self) -> anyhow::Result<(String, [u8; 32])> {
        let token = new_random_token()?;
        let digest = digest_token(&token);

        Ok((token, digest))
    }
}

fn new_random_token() -> anyhow::Result<String> {
    let mut bytes = [0; 32];
    OsRng.try_fill_bytes(&mut bytes)?;
    Ok(hex::encode(bytes))
}

fn digest_token(token: &str) -> [u8; 32] {
    Sha256::digest(token.as_bytes()).into()
}

fn hash_password(password: String) -> anyhow::Result<String> {
    let salt = SaltString::generate(&mut OsRng);
    let hash = Argon2::default().hash_password(password.as_bytes(), &salt)?;
    Ok(hash.to_string())
}
