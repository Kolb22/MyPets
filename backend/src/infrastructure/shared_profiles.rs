use async_trait::async_trait;

use super::Postgres;
use crate::{
    application::shared_profiles::SharedProfileRepository,
    domain::{EmergencyContact, SharedPetProfile},
};

#[async_trait]
impl SharedProfileRepository for Postgres {
    async fn find_by_active_token(&self, token: &str) -> anyhow::Result<Option<SharedPetProfile>> {
        let row = sqlx::query_as::<_, (String, Option<String>, Option<String>, Option<String>, Option<String>, Option<String>)>(
            "SELECT pets.name, pets.feeding_instructions, pets.routines, pets.medication_instructions,
                    CASE WHEN links.include_emergency_contact THEN pets.emergency_contact_name END,
                    CASE WHEN links.include_emergency_contact THEN pets.emergency_contact_phone END
             FROM pet_share_links AS links
             JOIN pets ON pets.id = links.pet_id
             WHERE links.token = $1 AND links.revoked_at IS NULL",
        )
        .bind(token)
        .fetch_optional(&self.0)
        .await?;

        Ok(row.map(
            |(
                name,
                feeding_instructions,
                routines,
                medication_instructions,
                contact_name,
                contact_phone,
            )| SharedPetProfile {
                name,
                feeding_instructions,
                routines,
                medication_instructions,
                emergency_contact: contact_name
                    .zip(contact_phone)
                    .map(|(name, phone)| EmergencyContact { name, phone }),
            },
        ))
    }

}
