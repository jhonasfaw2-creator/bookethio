ALTER TABLE "businesses" ADD COLUMN "custom_category" text;--> statement-breakpoint
ALTER TABLE "services" ADD COLUMN "is_premium" boolean DEFAULT false NOT NULL;--> statement-breakpoint
ALTER TABLE "services" ADD COLUMN "included" text[] DEFAULT '{}'::text[] NOT NULL;--> statement-breakpoint
ALTER TABLE "businesses" ADD CONSTRAINT "businesses_custom_category_check" CHECK ("businesses"."custom_category" is null or char_length("businesses"."custom_category") between 2 and 40);
