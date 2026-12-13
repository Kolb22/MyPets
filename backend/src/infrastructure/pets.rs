use async_trait::async_trait;
use sqlx::PgConnection;
use uuid::Uuid;

use super::{new_random_token, Postgres};
use crate::{
    application::pets::PetRepository,
    domain::{EmergencyContact, Pet, PetDraft, PetPatch, SharePreview, SharedPetProfile},
};

#[derive(sqlx::FromRow)]
struct PetRow {
    id: Uuid,
    name: String,
    feeding_instructions: Option<String>,
    routines: Option<String>,
    medication_instructions: Option<String>,
    emergency_contact_name: Option<String>,
    emergency_contact_phone: Option<String>,
}

#[derive(sqlx::FromRow)]
struct SharePreviewRow {
    #[sqlx(flatten)]
    pet: PetRow,
    active_setting: bool,
}

impl From<PetRow> for Pet {
    fn from(row: PetRow) -> Self {
        let emergency_contact = row
            .emergency_contact_name
            .zip(row.emergency_contact_phone)
            .map(|(name, phone)| EmergencyContact { name, phone });
        Self {
            id: row.id,
            profile: PetDraft {
                name: row.name,
                feeding_instructions: row.feeding_instructions,
                routines: row.routines,
                medication_instructions: row.medication_instructions,
                emergency_contact,
            },
        }
    }
}

#[async_trait]
impl PetRepository for Postgres {
    async fn get_or_create_share_token(
        &self,
        owner_id: Uuid,
        pet_id: Uuid,
        include_emergency_contact: Option<bool>,
    ) -> anyhow::Result<Option<String>> {
        let mut transaction = self.0.begin().await?;

        let Some(has_contact) = lock_owned_pet(&mut transaction, owner_id, pet_id).await? else {
            transaction.rollback().await?;
            return Ok(None);
        };
        let requested = include_emergency_contact.map(|include| include && has_contact);

        let active_token = sqlx::query_scalar::<_, String>(
            "SELECT token FROM pet_share_links WHERE pet_id = $1 AND revoked_at IS NULL",
        )
        .bind(pet_id)
        .fetch_optional(&mut *transaction)
        .await?;

        let token = match active_token {
            Some(token) => {
                if let Some(include) = requested {
                    sqlx::query(
                        "UPDATE pet_share_links SET include_emergency_contact = $2
                         WHERE token = $1 AND include_emergency_contact IS DISTINCT FROM $2",
                    )
                    .bind(&token)
                    .bind(include)
                    .execute(&mut *transaction)
                    .await?;
                }
                token
            }
            None => {
                let token = new_random_token()?;
                sqlx::query("INSERT INTO pet_share_links (pet_id, token, include_emergency_contact) VALUES ($1, $2, $3)")
                    .bind(pet_id)
                    .bind(&token)
                    .bind(requested.unwrap_or(false))
                    .execute(&mut *transaction)
                    .await?;
                token
            }
        };

        transaction.commit().await?;
        Ok(Some(token))
    }

    async fn revoke_share(&self, owner_id: Uuid, pet_id: Uuid) -> anyhow::Result<bool> {
        let mut transaction = self.0.begin().await?;
        if lock_owned_pet(&mut transaction, owner_id, pet_id)
            .await?
            .is_none()
        {
            transaction.rollback().await?;
            return Ok(false);
        }

        sqlx::query(
            "UPDATE pet_share_links SET revoked_at = CURRENT_TIMESTAMP
             WHERE pet_id = $1 AND revoked_at IS NULL",
        )
        .bind(pet_id)
        .execute(&mut *transaction)
        .await?;
        transaction.commit().await?;
        Ok(true)
    }

    async fn share_preview(
        &self,
        owner_id: Uuid,
        pet_id: Uuid,
        include_emergency_contact: Option<bool>,
    ) -> anyhow::Result<Option<SharePreview>> {
        let row = sqlx::query_as::<_, SharePreviewRow>(
            "SELECT pets.*, COALESCE(links.include_emergency_contact, false) AS active_setting
             FROM pets
             LEFT JOIN pet_share_links AS links ON links.pet_id = pets.id AND links.revoked_at IS NULL
             WHERE pets.id = $1 AND pets.owner_id = $2",
        )
        .bind(pet_id)
        .bind(owner_id)
        .fetch_optional(&self.0)
        .await?;

        Ok(row.map(|row| {
            let active_setting = row.active_setting;
            let profile = Pet::from(row.pet).profile;
            let can_include_emergency_contact = profile.emergency_contact.is_some();
            SharePreview {
                profile: SharedPetProfile {
                    name: profile.name,
                    feeding_instructions: profile.feeding_instructions,
                    routines: profile.routines,
                    medication_instructions: profile.medication_instructions,
                    emergency_contact: if include_emergency_contact.unwrap_or(active_setting) {
                        profile.emergency_contact
                    } else {
                        None
                    },
                },
                can_include_emergency_contact,
            }
        }))
    }

    async fn insert(&self, owner_id: Uuid, draft: PetDraft) -> anyhow::Result<Pet> {
        let contact = draft.emergency_contact.as_ref();
        let row = sqlx::query_as::<_, PetRow>(
            "INSERT INTO pets (
                id, owner_id, name, feeding_instructions, routines, medication_instructions,
                emergency_contact_name, emergency_contact_phone
             )
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
             RETURNING *",
        )
        .bind(Uuid::new_v4())
        .bind(owner_id)
        .bind(draft.name)
        .bind(draft.feeding_instructions)
        .bind(draft.routines)
        .bind(draft.medication_instructions)
        .bind(contact.map(|value| value.name.as_str()))
        .bind(contact.map(|value| value.phone.as_str()))
        .fetch_one(&self.0)
        .await?;

        Ok(row.into())
    }

    async fn update(
        &self,
        owner_id: Uuid,
        id: Uuid,
        patch: PetPatch,
    ) -> anyhow::Result<Option<Pet>> {
        let contact = patch.emergency_contact.as_ref().and_then(Option::as_ref);
        let row = sqlx::query_as::<_, PetRow>(
            "UPDATE pets SET
                name = COALESCE($3, name),
                feeding_instructions = CASE WHEN $4 THEN $5 ELSE feeding_instructions END,
                routines = CASE WHEN $6 THEN $7 ELSE routines END,
                medication_instructions = CASE WHEN $8 THEN $9 ELSE medication_instructions END,
                emergency_contact_name = CASE WHEN $10 THEN $11 ELSE emergency_contact_name END,
                emergency_contact_phone = CASE WHEN $10 THEN $12 ELSE emergency_contact_phone END
             WHERE owner_id = $1 AND id = $2
             RETURNING *",
        )
        .bind(owner_id)
        .bind(id)
        .bind(patch.name)
        .bind(patch.feeding_instructions.is_some())
        .bind(patch.feeding_instructions.flatten())
        .bind(patch.routines.is_some())
        .bind(patch.routines.flatten())
        .bind(patch.medication_instructions.is_some())
        .bind(patch.medication_instructions.flatten())
        .bind(patch.emergency_contact.is_some())
        .bind(contact.map(|value| value.name.as_str()))
        .bind(contact.map(|value| value.phone.as_str()))
        .fetch_optional(&self.0)
        .await?;

        Ok(row.map(Pet::from))
    }

    async fn list(&self, owner_id: Uuid) -> anyhow::Result<Vec<Pet>> {
        let rows = sqlx::query_as::<_, PetRow>(
            "SELECT * FROM pets WHERE owner_id = $1
             ORDER BY created_at DESC, id DESC",
        )
        .bind(owner_id)
        .fetch_all(&self.0)
        .await?;

        Ok(rows.into_iter().map(Pet::from).collect())
    }

    async fn find(&self, owner_id: Uuid, id: Uuid) -> anyhow::Result<Option<Pet>> {
        let row = sqlx::query_as::<_, PetRow>("SELECT * FROM pets WHERE owner_id = $1 AND id = $2")
            .bind(owner_id)
            .bind(id)
            .fetch_optional(&self.0)
            .await?;

        Ok(row.map(Pet::from))
    }
}

// Sharing and revoking take the same parent lock, even when no active link exists.
async fn lock_owned_pet(
    connection: &mut PgConnection,
    owner_id: Uuid,
    pet_id: Uuid,
) -> Result<Option<bool>, sqlx::Error> {
    sqlx::query_scalar(
        "SELECT emergency_contact_name IS NOT NULL FROM pets
         WHERE id = $1 AND owner_id = $2 FOR UPDATE",
    )
    .bind(pet_id)
    .bind(owner_id)
    .fetch_optional(connection)
    .await
}
