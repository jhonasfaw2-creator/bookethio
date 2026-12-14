CREATE TYPE "public"."queue_status" AS ENUM('WAITING', 'CALLED', 'SEATED', 'LEFT', 'SKIPPED');--> statement-breakpoint
ALTER TYPE "public"."booking_source" ADD VALUE 'QUEUE';--> statement-breakpoint
CREATE TABLE "come_back_sent" (
	"booking_id" uuid PRIMARY KEY NOT NULL,
	"sent_at" timestamp with time zone NOT NULL
);
--> statement-breakpoint
CREATE TABLE "loyalty_redemptions" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"business_id" uuid NOT NULL,
	"phone" text NOT NULL,
	"at_visits" integer NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "offers" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"business_id" uuid NOT NULL,
	"title" text NOT NULL,
	"details" text,
	"ends_at" timestamp with time zone NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "queue_entries" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"business_id" uuid NOT NULL,
	"customer_id" uuid NOT NULL,
	"service_id" uuid NOT NULL,
	"status" "queue_status" DEFAULT 'WAITING' NOT NULL,
	"joined_at" timestamp with time zone NOT NULL,
	"called_at" timestamp with time zone,
	"ended_at" timestamp with time zone,
	"booking_id" uuid
);
--> statement-breakpoint
ALTER TABLE "businesses" ADD COLUMN "queue_open" boolean DEFAULT false NOT NULL;--> statement-breakpoint
ALTER TABLE "businesses" ADD COLUMN "loyalty_every" smallint;--> statement-breakpoint
ALTER TABLE "businesses" ADD COLUMN "loyalty_reward" text;--> statement-breakpoint
ALTER TABLE "businesses" ADD COLUMN "come_back_weeks" smallint;--> statement-breakpoint
ALTER TABLE "come_back_sent" ADD CONSTRAINT "come_back_sent_booking_id_bookings_id_fk" FOREIGN KEY ("booking_id") REFERENCES "public"."bookings"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "loyalty_redemptions" ADD CONSTRAINT "loyalty_redemptions_business_id_businesses_id_fk" FOREIGN KEY ("business_id") REFERENCES "public"."businesses"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "offers" ADD CONSTRAINT "offers_business_id_businesses_id_fk" FOREIGN KEY ("business_id") REFERENCES "public"."businesses"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "queue_entries" ADD CONSTRAINT "queue_entries_business_id_businesses_id_fk" FOREIGN KEY ("business_id") REFERENCES "public"."businesses"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "queue_entries" ADD CONSTRAINT "queue_entries_customer_id_users_id_fk" FOREIGN KEY ("customer_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "queue_entries" ADD CONSTRAINT "queue_entries_service_id_services_id_fk" FOREIGN KEY ("service_id") REFERENCES "public"."services"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "queue_entries" ADD CONSTRAINT "queue_entries_booking_id_bookings_id_fk" FOREIGN KEY ("booking_id") REFERENCES "public"."bookings"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "loyalty_redemptions_lookup" ON "loyalty_redemptions" USING btree ("business_id","phone");--> statement-breakpoint
CREATE INDEX "offers_business_ends_idx" ON "offers" USING btree ("business_id","ends_at");--> statement-breakpoint
CREATE INDEX "queue_entries_business_idx" ON "queue_entries" USING btree ("business_id","joined_at");--> statement-breakpoint
CREATE UNIQUE INDEX "queue_entries_one_active" ON "queue_entries" USING btree ("business_id","customer_id") WHERE "queue_entries"."status" in ('WAITING', 'CALLED');