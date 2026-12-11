CREATE TYPE "public"."dispute_status" AS ENUM('OPEN', 'REFUNDED', 'REJECTED');--> statement-breakpoint
ALTER TYPE "public"."refund_reason" ADD VALUE 'NO_SHOW_DISPUTE';--> statement-breakpoint
CREATE TABLE "business_payouts" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"business_id" uuid NOT NULL,
	"amount_santim" integer NOT NULL,
	"reference" text NOT NULL,
	"note" text,
	"admin_id" uuid NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "business_payouts_amount_check" CHECK ("business_payouts"."amount_santim" > 0)
);
--> statement-breakpoint
CREATE TABLE "no_show_disputes" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"booking_id" uuid NOT NULL,
	"reason" text NOT NULL,
	"status" "dispute_status" DEFAULT 'OPEN' NOT NULL,
	"decided_by" uuid,
	"decided_at" timestamp with time zone,
	"decision_note" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "no_show_disputes_booking_id_unique" UNIQUE("booking_id"),
	CONSTRAINT "no_show_disputes_reason_check" CHECK (char_length("no_show_disputes"."reason") between 1 and 500)
);
--> statement-breakpoint
ALTER TABLE "bookings" ADD COLUMN "no_show_at" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "refunds" ADD COLUMN "resolved_by" uuid;--> statement-breakpoint
ALTER TABLE "refunds" ADD COLUMN "resolved_note" text;--> statement-breakpoint
ALTER TABLE "business_payouts" ADD CONSTRAINT "business_payouts_business_id_businesses_id_fk" FOREIGN KEY ("business_id") REFERENCES "public"."businesses"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "business_payouts" ADD CONSTRAINT "business_payouts_admin_id_users_id_fk" FOREIGN KEY ("admin_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "no_show_disputes" ADD CONSTRAINT "no_show_disputes_booking_id_bookings_id_fk" FOREIGN KEY ("booking_id") REFERENCES "public"."bookings"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "no_show_disputes" ADD CONSTRAINT "no_show_disputes_decided_by_users_id_fk" FOREIGN KEY ("decided_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "business_payouts_business_idx" ON "business_payouts" USING btree ("business_id");--> statement-breakpoint
CREATE INDEX "no_show_disputes_open_idx" ON "no_show_disputes" USING btree ("created_at") WHERE "no_show_disputes"."status" = 'OPEN';--> statement-breakpoint
ALTER TABLE "refunds" ADD CONSTRAINT "refunds_resolved_by_users_id_fk" FOREIGN KEY ("resolved_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;