CREATE TYPE "public"."business_status" AS ENUM('PENDING', 'APPROVED', 'REJECTED', 'SUSPENDED');--> statement-breakpoint
CREATE TABLE "businesses" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"owner_id" uuid NOT NULL,
	"slug" text NOT NULL,
	"name" text NOT NULL,
	"category_id" text NOT NULL,
	"phone" text NOT NULL,
	"location" text NOT NULL,
	"full_address" text,
	"description" text,
	"logo_url" text,
	"cover_url" text,
	"gallery" text[] DEFAULT '{}'::text[] NOT NULL,
	"open_time" smallint NOT NULL,
	"close_time" smallint NOT NULL,
	"status" "business_status" DEFAULT 'PENDING' NOT NULL,
	"instant_booking" boolean DEFAULT false NOT NULL,
	"accepting_bookings" boolean DEFAULT true NOT NULL,
	"rating_avg" numeric(2, 1) DEFAULT 0 NOT NULL,
	"rating_count" integer DEFAULT 0 NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "businesses_owner_id_unique" UNIQUE("owner_id"),
	CONSTRAINT "businesses_slug_unique" UNIQUE("slug"),
	CONSTRAINT "businesses_hours_check" CHECK ("businesses"."open_time" >= 0 and "businesses"."close_time" <= 24 and "businesses"."open_time" < "businesses"."close_time")
);
--> statement-breakpoint
CREATE TABLE "categories" (
	"id" text PRIMARY KEY NOT NULL,
	"name" text NOT NULL,
	"name_am" text NOT NULL,
	"icon_name" text NOT NULL,
	"is_active" boolean DEFAULT true NOT NULL,
	"sort_order" integer DEFAULT 0 NOT NULL
);
--> statement-breakpoint
CREATE TABLE "days_off" (
	"business_id" uuid NOT NULL,
	"date" date NOT NULL,
	"reason" text,
	CONSTRAINT "days_off_business_id_date_pk" PRIMARY KEY("business_id","date")
);
--> statement-breakpoint
CREATE TABLE "services" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"business_id" uuid NOT NULL,
	"name" text NOT NULL,
	"description" text,
	"duration_mins" smallint NOT NULL,
	"price_santim" integer NOT NULL,
	"is_active" boolean DEFAULT true NOT NULL,
	"deleted_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "services_values_check" CHECK ("services"."duration_mins" between 5 and 480 and "services"."price_santim" >= 0)
);
--> statement-breakpoint
CREATE TABLE "working_hours" (
	"business_id" uuid NOT NULL,
	"day_of_week" smallint NOT NULL,
	"open_min" smallint NOT NULL,
	"close_min" smallint NOT NULL,
	"break_start_min" smallint,
	"break_end_min" smallint,
	CONSTRAINT "working_hours_business_id_day_of_week_pk" PRIMARY KEY("business_id","day_of_week"),
	CONSTRAINT "working_hours_check" CHECK ("working_hours"."day_of_week" between 0 and 6
        and "working_hours"."open_min" >= 0 and "working_hours"."close_min" <= 1440 and "working_hours"."open_min" < "working_hours"."close_min"
        and (("working_hours"."break_start_min" is null and "working_hours"."break_end_min" is null)
          or ("working_hours"."break_start_min" is not null and "working_hours"."break_end_min" is not null
              and "working_hours"."break_start_min" >= "working_hours"."open_min" and "working_hours"."break_start_min" < "working_hours"."break_end_min"
              and "working_hours"."break_end_min" <= "working_hours"."close_min")))
);
--> statement-breakpoint
ALTER TABLE "businesses" ADD CONSTRAINT "businesses_owner_id_users_id_fk" FOREIGN KEY ("owner_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "businesses" ADD CONSTRAINT "businesses_category_id_categories_id_fk" FOREIGN KEY ("category_id") REFERENCES "public"."categories"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "days_off" ADD CONSTRAINT "days_off_business_id_businesses_id_fk" FOREIGN KEY ("business_id") REFERENCES "public"."businesses"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "services" ADD CONSTRAINT "services_business_id_businesses_id_fk" FOREIGN KEY ("business_id") REFERENCES "public"."businesses"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "working_hours" ADD CONSTRAINT "working_hours_business_id_businesses_id_fk" FOREIGN KEY ("business_id") REFERENCES "public"."businesses"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "businesses_category_idx" ON "businesses" USING btree ("category_id");--> statement-breakpoint
CREATE INDEX "services_business_idx" ON "services" USING btree ("business_id");