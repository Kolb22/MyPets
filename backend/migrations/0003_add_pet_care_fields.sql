ALTER TABLE pets
    ADD COLUMN routines text CHECK (char_length(routines) BETWEEN 1 AND 1000),
    ADD COLUMN medication_instructions text CHECK (char_length(medication_instructions) BETWEEN 1 AND 1000),
    ADD COLUMN emergency_contact_name text CHECK (char_length(emergency_contact_name) BETWEEN 1 AND 80),
    ADD COLUMN emergency_contact_phone text CHECK (char_length(emergency_contact_phone) BETWEEN 1 AND 40),
    ADD CONSTRAINT pets_emergency_contact_complete
        CHECK ((emergency_contact_name IS NULL) = (emergency_contact_phone IS NULL));
