CREATE TYPE "public"."deposit_type" AS ENUM('PERCENT', 'FIXED', 'FULL');--> statement-breakpoint
CREATE TYPE "public"."payment_gateway" AS ENUM('MOCK', 'CHAPA', 'TELEBIRR');--> statement-breakpoint
CREATE TYPE "public"."payment_status" AS ENUM('PENDING', 'SUCCEEDED', 'FAILED', 'EXPIRED');--> statement-breakpoint
CREATE TYPE "public"."refund_reason" AS ENUM('BUSINESS_CANCELLED', 'CUSTOMER_CANCELLED_EARLY', 'LATE_PAYMENT', 'DUPLICATE');--> statement-breakpoint
CREATE TYPE "public"."refund_status" AS ENUM('PENDING', 'SUCCEEDED', 'FAILED');--> statement-breakpoint
-- A new enum value can't be used in the transaction that adds it, and the overlap rule below uses
-- it, so the type is rebuilt instead of ALTER TYPE ... ADD VALUE.
ALTER TABLE "bookings" DROP CONSTRAINT "bookings_no_overlap";--> statement-breakpoint
DROP INDEX "bookings_pending_respond_by_idx";--> statement-breakpoint
ALTER TYPE "public"."booking_status" RENAME TO "booking_status_old";--> statement-breakpoint
CREATE TYPE "public"."booking_status" AS ENUM('AWAITING_PAYMENT', 'PENDING', 'CONFIRMED', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED', 'NO_SHOW', 'DECLINED', 'EXPIRED');--> statement-breakpoint
ALTER TABLE "bookings" ALTER COLUMN "status" TYPE "public"."booking_status" USING "status"::text::"public"."booking_status";--> statement-breakpoint
DROP TYPE "public"."booking_status_old";--> statement-breakpoint
CREATE INDEX "bookings_pending_respond_by_idx" ON "bookings" USING btree ("respond_by") WHERE "bookings"."status" = 'PENDING';--> statement-breakpoint
-- A time held for payment is taken too: nobody else can book it while the customer pays.
ALTER TABLE "bookings" ADD CONSTRAINT "bookings_no_overlap" EXCLUDE USING gist (
  "business_id" WITH =,
  "seat" WITH =,
  tstzrange("starts_at", "ends_at", '[)') WITH &&
) WHERE ("status" IN ('AWAITING_PAYMENT', 'PENDING', 'CONFIRMED', 'IN_PROGRESS'));--> statement-breakpoint
CREATE TABLE "payments" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"booking_id" uuid NOT NULL,
	"gateway" "payment_gateway" NOT NULL,
	"merchant_reference" text NOT NULL,
	"gateway_reference" text,
	"status" "payment_status" DEFAULT 'PENDING' NOT NULL,
	"amount_santim" integer NOT NULL,
	"platform_fee_santim" integer NOT NULL,
	"gateway_fee_santim" integer DEFAULT 0 NOT NULL,
	"checkout_url" text,
	"expires_at" timestamp with time zone,
	"paid_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "payments_merchant_reference_unique" UNIQUE("merchant_reference"),
	CONSTRAINT "payments_amount_check" CHECK ("payments"."amount_santim" > 0 and "payments"."platform_fee_santim" between 0 and "payments"."amount_santim")
);
--> statement-breakpoint
CREATE TABLE "refunds" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"payment_id" uuid NOT NULL,
	"amount_santim" integer NOT NULL,
	"reason" "refund_reason" NOT NULL,
	"status" "refund_status" DEFAULT 'PENDING' NOT NULL,
	"gateway_reference" text,
	"attempts" smallint DEFAULT 0 NOT NULL,
	"last_error" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "refunds_amount_check" CHECK ("refunds"."amount_santim" > 0)
);
--> statement-breakpoint
ALTER TABLE "bookings" ADD COLUMN "deposit_santim" integer DEFAULT 0 NOT NULL;--> statement-breakpoint
ALTER TABLE "bookings" ADD COLUMN "payment_due_by" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "bookings" ADD COLUMN "cancel_window_hours" smallint DEFAULT 24 NOT NULL;--> statement-breakpoint
ALTER TABLE "bookings" ADD COLUMN "move_count" smallint DEFAULT 0 NOT NULL;--> statement-breakpoint
ALTER TABLE "businesses" ADD COLUMN "deposit_type" "deposit_type" DEFAULT 'PERCENT' NOT NULL;--> statement-breakpoint
ALTER TABLE "businesses" ADD COLUMN "deposit_value" integer DEFAULT 10 NOT NULL;--> statement-breakpoint
ALTER TABLE "businesses" ADD COLUMN "cancel_window_hours" smallint DEFAULT 24 NOT NULL;--> statement-breakpoint
ALTER TABLE "payments" ADD CONSTRAINT "payments_booking_id_bookings_id_fk" FOREIGN KEY ("booking_id") REFERENCES "public"."bookings"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "refunds" ADD CONSTRAINT "refunds_payment_id_payments_id_fk" FOREIGN KEY ("payment_id") REFERENCES "public"."payments"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "payments_booking_idx" ON "payments" USING btree ("booking_id");--> statement-breakpoint
CREATE INDEX "payments_pending_idx" ON "payments" USING btree ("created_at") WHERE "payments"."status" = 'PENDING';--> statement-breakpoint
CREATE UNIQUE INDEX "refunds_payment_unique" ON "refunds" USING btree ("payment_id");--> statement-breakpoint
CREATE INDEX "refunds_pending_idx" ON "refunds" USING btree ("created_at") WHERE "refunds"."status" = 'PENDING';--> statement-breakpoint
CREATE INDEX "bookings_payment_due_idx" ON "bookings" USING btree ("payment_due_by") WHERE "bookings"."status" = 'AWAITING_PAYMENT';--> statement-breakpoint
ALTER TABLE "bookings" ADD CONSTRAINT "bookings_deposit_check" CHECK ("bookings"."deposit_santim" between 0 and "bookings"."price_santim");--> statement-breakpoint
ALTER TABLE "businesses" ADD CONSTRAINT "businesses_deposit_check" CHECK (("businesses"."deposit_type" <> 'PERCENT' or "businesses"."deposit_value" between 10 and 100) and "businesses"."deposit_value" >= 0);--> statement-breakpoint
ALTER TABLE "businesses" ADD CONSTRAINT "businesses_cancel_window_check" CHECK ("businesses"."cancel_window_hours" between 0 and 168);