-- Schema of a database left at user_version 18: dumped from AppDatabase
-- at commit e6847d1, plus the clock row PullMutations.install writes. The
-- tables did not change while the app stayed at this version.
-- Do not edit.
CREATE TABLE "concepts" ("id" TEXT NOT NULL, "list_id" TEXT NOT NULL REFERENCES vocabulary_lists (id), "category" TEXT NULL, "notes" TEXT NULL, "image_url" TEXT NULL, "example_fr" TEXT NULL, "example_ko" TEXT NULL, "seed_id" TEXT NULL, "position" INTEGER NULL, "is_synced" INTEGER NOT NULL DEFAULT 0 CHECK ("is_synced" IN (0, 1)), "is_deleted" INTEGER NOT NULL DEFAULT 0 CHECK ("is_deleted" IN (0, 1)), "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, PRIMARY KEY ("id"));
CREATE TABLE "grammar_progress" ("id" TEXT NOT NULL, "user_id" TEXT NOT NULL, "rule_id" TEXT NOT NULL, "shown" INTEGER NOT NULL DEFAULT 0, "correct" INTEGER NOT NULL DEFAULT 0, "mastered_at" INTEGER NULL, "is_synced" INTEGER NOT NULL DEFAULT 0 CHECK ("is_synced" IN (0, 1)), "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, PRIMARY KEY ("id"));
CREATE TABLE "local_profile" ("id" TEXT NOT NULL, "created_at" INTEGER NOT NULL, "source" TEXT NOT NULL, "linked_account_id" TEXT NULL, PRIMARY KEY ("id"));
CREATE TABLE pull_last_mutation (
        scope TEXT NOT NULL,
        owner_id TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        direction TEXT NOT NULL,
        revision INTEGER NOT NULL,
        PRIMARY KEY (scope, owner_id, entity_id, direction)
      ) WITHOUT ROWID
    ;
CREATE TABLE pull_mutation_clock (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        revision INTEGER NOT NULL
      );
CREATE TABLE "quiz_sessions" ("id" TEXT NOT NULL, "user_id" TEXT NOT NULL, "list_id" TEXT NULL, "list_name" TEXT NOT NULL, "mode" TEXT NOT NULL, "direction" TEXT NOT NULL, "card_count" INTEGER NOT NULL, "correct_count" INTEGER NOT NULL, "duration_seconds" INTEGER NOT NULL, "mastered_word_count" INTEGER NOT NULL, "completed_at" INTEGER NOT NULL, PRIMARY KEY ("id"));
CREATE TABLE "quiz_study_days" ("user_id" TEXT NOT NULL, "study_date" TEXT NOT NULL, "is_synced" INTEGER NOT NULL DEFAULT 0 CHECK ("is_synced" IN (0, 1)), PRIMARY KEY ("user_id", "study_date"));
CREATE TABLE "review_events" ("id" TEXT NOT NULL, "user_id" TEXT NOT NULL, "variant_id" TEXT NOT NULL, "direction" TEXT NOT NULL, "list_id" TEXT NULL, "mode" TEXT NOT NULL, "correct" INTEGER NOT NULL CHECK ("correct" IN (0, 1)), "rating" TEXT NOT NULL, "response_time_ms" INTEGER NULL, "retry_count" INTEGER NULL, "created_at" INTEGER NOT NULL, "is_synced" INTEGER NOT NULL DEFAULT 0 CHECK ("is_synced" IN (0, 1)), PRIMARY KEY ("id"));
CREATE TABLE "shared_import_bootstrap" ("id" TEXT NOT NULL, "snapshot" TEXT NOT NULL, PRIMARY KEY ("id"));
CREATE TABLE "variant_progress" ("id" TEXT NOT NULL, "user_id" TEXT NOT NULL, "variant_id" TEXT NOT NULL REFERENCES word_variants (id), "direction" TEXT NOT NULL, "stability" REAL NOT NULL DEFAULT 0.0, "difficulty" REAL NOT NULL DEFAULT 5.0, "elapsed_days" INTEGER NOT NULL DEFAULT 0, "scheduled_days" INTEGER NOT NULL DEFAULT 0, "reps" INTEGER NOT NULL DEFAULT 0, "lapses" INTEGER NOT NULL DEFAULT 0, "state" TEXT NOT NULL DEFAULT 'newCard', "last_review" INTEGER NULL, "next_review" INTEGER NULL, "times_shown" INTEGER NOT NULL DEFAULT 0, "times_correct" INTEGER NOT NULL DEFAULT 0, "mastery_level" REAL NOT NULL DEFAULT 0.0, "is_synced" INTEGER NOT NULL DEFAULT 0 CHECK ("is_synced" IN (0, 1)), "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, PRIMARY KEY ("id"));
CREATE TABLE "vocabulary_lists" ("id" TEXT NOT NULL, "owner_id" TEXT NOT NULL, "name" TEXT NOT NULL, "description" TEXT NULL, "visibility" TEXT NOT NULL DEFAULT 'private', "word_count" INTEGER NOT NULL DEFAULT 0, "share_token" TEXT NULL, "imported_from_share_token" TEXT NULL, "lang_a" TEXT NOT NULL DEFAULT 'fr', "lang_b" TEXT NOT NULL DEFAULT 'ko', "origin" TEXT NOT NULL DEFAULT 'user', "seed_id" TEXT NULL, "is_synced" INTEGER NOT NULL DEFAULT 0 CHECK ("is_synced" IN (0, 1)), "is_deleted" INTEGER NOT NULL DEFAULT 0 CHECK ("is_deleted" IN (0, 1)), "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, PRIMARY KEY ("id"));
CREATE TABLE "word_variants" ("id" TEXT NOT NULL, "concept_id" TEXT NOT NULL REFERENCES concepts (id), "word" TEXT NOT NULL, "lang_code" TEXT NOT NULL, "register_tag" TEXT NOT NULL DEFAULT 'neutral', "context_tags" TEXT NOT NULL DEFAULT '[]', "is_primary" INTEGER NOT NULL DEFAULT 0 CHECK ("is_primary" IN (0, 1)), "audio_hash" TEXT NULL, "audio_voice_id" TEXT NULL, "audio_path" TEXT NULL, "position" INTEGER NOT NULL DEFAULT 0, "example" TEXT NULL, "is_synced" INTEGER NOT NULL DEFAULT 0 CHECK ("is_synced" IN (0, 1)), "is_deleted" INTEGER NOT NULL DEFAULT 0 CHECK ("is_deleted" IN (0, 1)), "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, PRIMARY KEY ("id"));
CREATE INDEX idx_concepts_list_id ON concepts(list_id);
CREATE INDEX idx_concepts_pending ON concepts(is_synced, list_id);
CREATE INDEX idx_lists_pending ON vocabulary_lists(is_synced, owner_id, id);
CREATE UNIQUE INDEX idx_progress_identity ON variant_progress(user_id, variant_id, direction);
CREATE INDEX idx_progress_pending ON variant_progress(is_synced, user_id);
CREATE INDEX idx_progress_user_next ON variant_progress(user_id, next_review);
CREATE INDEX idx_review_events_pending ON review_events(is_synced, user_id);
CREATE INDEX idx_review_events_user ON review_events(user_id, created_at);
CREATE INDEX idx_sessions_user ON quiz_sessions(user_id, completed_at);
CREATE INDEX idx_variants_concept_id ON word_variants(concept_id, lang_code);
CREATE INDEX idx_variants_pending ON word_variants(is_synced, concept_id);
CREATE TRIGGER pull_mutation_concepts_delete
          AFTER DELETE ON "concepts"
          
          BEGIN
            UPDATE pull_mutation_clock SET revision = revision + 1 WHERE id = 1;
                      INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'concept', '', OLD.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'conceptBranch', '', OLD.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', OLD.list_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          END;
CREATE TRIGGER pull_mutation_concepts_insert
          AFTER INSERT ON "concepts"
          
          BEGIN
            UPDATE pull_mutation_clock SET revision = revision + 1 WHERE id = 1;
                      INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'concept', '', NEW.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'conceptBranch', '', NEW.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', NEW.list_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          END;
CREATE TRIGGER pull_mutation_concepts_update
          AFTER UPDATE ON "concepts"
          WHEN OLD."id" IS NOT NEW."id" OR OLD."list_id" IS NOT NEW."list_id" OR OLD."category" IS NOT NEW."category" OR OLD."notes" IS NOT NEW."notes" OR OLD."image_url" IS NOT NEW."image_url" OR OLD."example_fr" IS NOT NEW."example_fr" OR OLD."example_ko" IS NOT NEW."example_ko" OR OLD."seed_id" IS NOT NEW."seed_id" OR OLD."is_synced" IS NOT NEW."is_synced" OR OLD."is_deleted" IS NOT NEW."is_deleted" OR OLD."created_at" IS NOT NEW."created_at" OR OLD."updated_at" IS NOT NEW."updated_at"
          BEGIN
            UPDATE pull_mutation_clock SET revision = revision + 1 WHERE id = 1;
                      INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'concept', '', NEW.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'conceptBranch', '', NEW.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', NEW.list_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'concept', '', OLD.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'conceptBranch', '', OLD.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', OLD.list_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          END;
CREATE TRIGGER pull_mutation_variant_progress_delete
          AFTER DELETE ON "variant_progress"
          
          BEGIN
            UPDATE pull_mutation_clock SET revision = revision + 1 WHERE id = 1;
                      INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'progress', OLD.user_id, OLD.variant_id, OLD.direction,
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'variantBranch', OLD.user_id, OLD.variant_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'conceptBranch', '', c.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
          FROM word_variants w
      JOIN concepts c ON c.id = w.concept_id
      JOIN vocabulary_lists l ON l.id = c.list_id
      WHERE w.id = OLD.variant_id AND l.owner_id = OLD.user_id
    
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', l.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
          FROM word_variants w
      JOIN concepts c ON c.id = w.concept_id
      JOIN vocabulary_lists l ON l.id = c.list_id
      WHERE w.id = OLD.variant_id AND l.owner_id = OLD.user_id
    
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          END;
CREATE TRIGGER pull_mutation_variant_progress_insert
          AFTER INSERT ON "variant_progress"
          
          BEGIN
            UPDATE pull_mutation_clock SET revision = revision + 1 WHERE id = 1;
                      INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'progress', NEW.user_id, NEW.variant_id, NEW.direction,
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'variantBranch', NEW.user_id, NEW.variant_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'conceptBranch', '', c.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
          FROM word_variants w
      JOIN concepts c ON c.id = w.concept_id
      JOIN vocabulary_lists l ON l.id = c.list_id
      WHERE w.id = NEW.variant_id AND l.owner_id = NEW.user_id
    
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', l.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
          FROM word_variants w
      JOIN concepts c ON c.id = w.concept_id
      JOIN vocabulary_lists l ON l.id = c.list_id
      WHERE w.id = NEW.variant_id AND l.owner_id = NEW.user_id
    
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          END;
CREATE TRIGGER pull_mutation_variant_progress_update
          AFTER UPDATE ON "variant_progress"
          WHEN OLD."id" IS NOT NEW."id" OR OLD."user_id" IS NOT NEW."user_id" OR OLD."variant_id" IS NOT NEW."variant_id" OR OLD."direction" IS NOT NEW."direction" OR OLD."stability" IS NOT NEW."stability" OR OLD."difficulty" IS NOT NEW."difficulty" OR OLD."elapsed_days" IS NOT NEW."elapsed_days" OR OLD."scheduled_days" IS NOT NEW."scheduled_days" OR OLD."reps" IS NOT NEW."reps" OR OLD."lapses" IS NOT NEW."lapses" OR OLD."state" IS NOT NEW."state" OR OLD."last_review" IS NOT NEW."last_review" OR OLD."next_review" IS NOT NEW."next_review" OR OLD."times_shown" IS NOT NEW."times_shown" OR OLD."times_correct" IS NOT NEW."times_correct" OR OLD."mastery_level" IS NOT NEW."mastery_level" OR OLD."is_synced" IS NOT NEW."is_synced" OR OLD."created_at" IS NOT NEW."created_at" OR OLD."updated_at" IS NOT NEW."updated_at"
          BEGIN
            UPDATE pull_mutation_clock SET revision = revision + 1 WHERE id = 1;
                      INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'progress', NEW.user_id, NEW.variant_id, NEW.direction,
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'variantBranch', NEW.user_id, NEW.variant_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'conceptBranch', '', c.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
          FROM word_variants w
      JOIN concepts c ON c.id = w.concept_id
      JOIN vocabulary_lists l ON l.id = c.list_id
      WHERE w.id = NEW.variant_id AND l.owner_id = NEW.user_id
    
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', l.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
          FROM word_variants w
      JOIN concepts c ON c.id = w.concept_id
      JOIN vocabulary_lists l ON l.id = c.list_id
      WHERE w.id = NEW.variant_id AND l.owner_id = NEW.user_id
    
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'progress', OLD.user_id, OLD.variant_id, OLD.direction,
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'variantBranch', OLD.user_id, OLD.variant_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'conceptBranch', '', c.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
          FROM word_variants w
      JOIN concepts c ON c.id = w.concept_id
      JOIN vocabulary_lists l ON l.id = c.list_id
      WHERE w.id = OLD.variant_id AND l.owner_id = OLD.user_id
    
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', l.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
          FROM word_variants w
      JOIN concepts c ON c.id = w.concept_id
      JOIN vocabulary_lists l ON l.id = c.list_id
      WHERE w.id = OLD.variant_id AND l.owner_id = OLD.user_id
    
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          END;
CREATE TRIGGER pull_mutation_vocabulary_lists_delete
          AFTER DELETE ON "vocabulary_lists"
          
          BEGIN
            UPDATE pull_mutation_clock SET revision = revision + 1 WHERE id = 1;
                      INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'list', '', OLD.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', OLD.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          END;
CREATE TRIGGER pull_mutation_vocabulary_lists_insert
          AFTER INSERT ON "vocabulary_lists"
          
          BEGIN
            UPDATE pull_mutation_clock SET revision = revision + 1 WHERE id = 1;
                      INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'list', '', NEW.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', NEW.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          END;
CREATE TRIGGER pull_mutation_vocabulary_lists_update
          AFTER UPDATE ON "vocabulary_lists"
          WHEN OLD."id" IS NOT NEW."id" OR OLD."owner_id" IS NOT NEW."owner_id" OR OLD."name" IS NOT NEW."name" OR OLD."description" IS NOT NEW."description" OR OLD."visibility" IS NOT NEW."visibility" OR OLD."word_count" IS NOT NEW."word_count" OR OLD."share_token" IS NOT NEW."share_token" OR OLD."imported_from_share_token" IS NOT NEW."imported_from_share_token" OR OLD."lang_a" IS NOT NEW."lang_a" OR OLD."lang_b" IS NOT NEW."lang_b" OR OLD."origin" IS NOT NEW."origin" OR OLD."seed_id" IS NOT NEW."seed_id" OR OLD."is_synced" IS NOT NEW."is_synced" OR OLD."is_deleted" IS NOT NEW."is_deleted" OR OLD."created_at" IS NOT NEW."created_at" OR OLD."updated_at" IS NOT NEW."updated_at"
          BEGIN
            UPDATE pull_mutation_clock SET revision = revision + 1 WHERE id = 1;
                      INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'list', '', NEW.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', NEW.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'list', '', OLD.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', OLD.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          END;
CREATE TRIGGER pull_mutation_word_variants_delete
          AFTER DELETE ON "word_variants"
          
          BEGIN
            UPDATE pull_mutation_clock SET revision = revision + 1 WHERE id = 1;
                      INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'variant', '', OLD.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'variantBranch', '', OLD.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'conceptBranch', '', OLD.concept_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', c.list_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    FROM concepts c WHERE c.id = OLD.concept_id
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          END;
CREATE TRIGGER pull_mutation_word_variants_insert
          AFTER INSERT ON "word_variants"
          
          BEGIN
            UPDATE pull_mutation_clock SET revision = revision + 1 WHERE id = 1;
                      INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'variant', '', NEW.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'variantBranch', '', NEW.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'conceptBranch', '', NEW.concept_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', c.list_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    FROM concepts c WHERE c.id = NEW.concept_id
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          END;
CREATE TRIGGER pull_mutation_word_variants_update
          AFTER UPDATE ON "word_variants"
          WHEN OLD."id" IS NOT NEW."id" OR OLD."concept_id" IS NOT NEW."concept_id" OR OLD."word" IS NOT NEW."word" OR OLD."lang_code" IS NOT NEW."lang_code" OR OLD."register_tag" IS NOT NEW."register_tag" OR OLD."context_tags" IS NOT NEW."context_tags" OR OLD."is_primary" IS NOT NEW."is_primary" OR OLD."audio_hash" IS NOT NEW."audio_hash" OR OLD."audio_voice_id" IS NOT NEW."audio_voice_id" OR OLD."audio_path" IS NOT NEW."audio_path" OR OLD."position" IS NOT NEW."position" OR OLD."example" IS NOT NEW."example" OR OLD."is_synced" IS NOT NEW."is_synced" OR OLD."is_deleted" IS NOT NEW."is_deleted" OR OLD."created_at" IS NOT NEW."created_at" OR OLD."updated_at" IS NOT NEW."updated_at"
          BEGIN
            UPDATE pull_mutation_clock SET revision = revision + 1 WHERE id = 1;
                      INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'variant', '', NEW.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'variantBranch', '', NEW.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'conceptBranch', '', NEW.concept_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', c.list_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    FROM concepts c WHERE c.id = NEW.concept_id
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'variant', '', OLD.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'variantBranch', '', OLD.id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'conceptBranch', '', OLD.concept_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    WHERE 1
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
          INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT 'listBranch', '', c.list_id, '',
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    FROM concepts c WHERE c.id = OLD.concept_id
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  
    
          END;
INSERT OR IGNORE INTO pull_mutation_clock(id, revision) VALUES (1, 0);
