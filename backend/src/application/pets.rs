use async_trait::async_trait;
use uuid::Uuid;

use super::SessionRepository;
use crate::domain::{Pet, PetDraft, PetPatch, SharePreview};

#[async_trait]
pub trait PetRepository: Send + Sync {
    async fn get_or_create_share_token(
        &self,
        owner_id: Uuid,
        pet_id: Uuid,
        include_emergency_contact: Option<bool>,
    ) -> anyhow::Result<Option<String>>;
    async fn revoke_share(&self, owner_id: Uuid, pet_id: Uuid) -> anyhow::Result<bool>;

    async fn share_preview(
        &self,
        owner_id: Uuid,
        pet_id: Uuid,
        include_emergency_contact: Option<bool>,
    ) -> anyhow::Result<Option<SharePreview>>;

    async fn insert(&self, owner_id: Uuid, draft: PetDraft) -> anyhow::Result<Pet>;
    async fn update(
        &self,
        owner_id: Uuid,
        id: Uuid,
        patch: PetPatch,
    ) -> anyhow::Result<Option<Pet>>;
    async fn list(&self, owner_id: Uuid) -> anyhow::Result<Vec<Pet>>;
    async fn find(&self, owner_id: Uuid, id: Uuid) -> anyhow::Result<Option<Pet>>;
}

pub struct OwnerPets {
    pets: Box<dyn PetRepository>,
    sessions: Box<dyn SessionRepository>,
}

impl OwnerPets {
    pub fn new(
        pets: impl PetRepository + 'static,
        sessions: impl SessionRepository + 'static,
    ) -> Self {
        Self {
            pets: Box::new(pets),
            sessions: Box::new(sessions),
        }
    }

    pub async fn authenticate(&self, token: &str) -> anyhow::Result<Option<Uuid>> {
        self.sessions.find_active_user(token).await
    }

    pub async fn create(&self, owner_id: Uuid, draft: PetDraft) -> anyhow::Result<Pet> {
        self.pets.insert(owner_id, draft).await
    }

    pub async fn update(
        &self,
        owner_id: Uuid,
        id: Uuid,
        patch: PetPatch,
    ) -> anyhow::Result<Option<Pet>> {
        self.pets.update(owner_id, id, patch).await
    }

    pub async fn list(&self, owner_id: Uuid) -> anyhow::Result<Vec<Pet>> {
        self.pets.list(owner_id).await
    }

    pub async fn share(
        &self,
        owner_id: Uuid,
        id: Uuid,
        include_emergency_contact: Option<bool>,
    ) -> anyhow::Result<Option<String>> {
        self.pets
            .get_or_create_share_token(owner_id, id, include_emergency_contact)
            .await
    }

    pub async fn revoke_share(&self, owner_id: Uuid, id: Uuid) -> anyhow::Result<bool> {
        self.pets.revoke_share(owner_id, id).await
    }

    pub async fn share_preview(
        &self,
        owner_id: Uuid,
        id: Uuid,
        include_emergency_contact: Option<bool>,
    ) -> anyhow::Result<Option<SharePreview>> {
        self.pets
            .share_preview(owner_id, id, include_emergency_contact)
            .await
    }

    pub async fn detail(&self, owner_id: Uuid, id: Uuid) -> anyhow::Result<Option<Pet>> {
        self.pets.find(owner_id, id).await
    }
}
