-- Each column says its unit, and each attribute of a model has one name: the field, the option, the heading and the
-- column (the fifth review, D6, 2026-12-01).  The zones and the ceiling are percentages of the threshold heart rate,
-- the decays are days, and an impulse is "per 10 seconds" (calc.nim).
alter table ff_model rename column zone1 to zone1_pct;
alter table ff_model rename column zone2 to zone2_pct;
alter table ff_model rename column zone3 to zone3_pct;
alter table ff_model rename column zone4 to zone4_pct;
alter table ff_model rename column zone5 to zone5_pct;
alter table ff_model rename column ceiling to ceiling_pct;
alter table ff_model rename column fitness_days to fitness_decay_d;
alter table ff_model rename column fatigue_days to fatigue_decay_d;
alter table impulse rename column value to value_per_10s;
