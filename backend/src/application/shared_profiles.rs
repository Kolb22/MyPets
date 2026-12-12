use async_trait::async_trait;

use crate::domain::SharedPetProfile;

#[async_trait]
pub trait SharedProfileRepository: Send + Sync {
    async fn find_by_active_token(&self, token: &str) -> anyhow::Result<Option<SharedPetProfile>>;
}

pub struct SharedProfiles {
    profiles: Box<dyn SharedProfileRepository>,
}

impl SharedProfiles {
    pub fn new(profiles: impl SharedProfileRepository + 'static) -> Self {
        Self {
            profiles: Box::new(profiles),
        }
    }

    pub async fn find(&self, token: &str) -> anyhow::Result<Option<SharedPetProfile>> {
        if token.len() != 64 || !token.bytes().all(|byte| byte.is_ascii_hexdigit()) {
            return Ok(None);
        }
        self.profiles.find_by_active_token(token).await
    }
}
