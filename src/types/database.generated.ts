
export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[]

export type Database = {
  
  "graphql_public": {
          Tables: {
            [_ in never]: never
          }
          Views: {
            [_ in never]: never
          }
          Functions: {
            "graphql":
{ Args: { "extensions"?: Json,"operationName"?: string,"query"?: string,"variables"?: Json }; Returns: Json
                           }
          }
          Enums: {
            [_ in never]: never
          }
          CompositeTypes: {
            [_ in never]: never
          }
        },"public": {
          Tables: {
            "award_results": {
                  Row: {
                    "award_key": string,"award_title": string,"finalized_at": string,"metric_value": number,"startup_id": string,"startup_name": string,"team_id": string,"team_name": string
                  }
                  ComputedFields: never
                  Insert: {
                    "award_key": string,"award_title": string,"finalized_at"?: string,"metric_value": number,"startup_id": string,"startup_name": string,"team_id": string,"team_name": string
                  }
                  Update: {
                    "award_key"?: string,"award_title"?: string,"finalized_at"?: string,"metric_value"?: number,"startup_id"?: string,"startup_name"?: string,"team_id"?: string,"team_name"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "award_results_startup_id_fkey"
      columns: ["startup_id"]
isOneToOne: false
      referencedRelation: "startups"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "award_results_team_id_fkey"
      columns: ["team_id"]
isOneToOne: false
      referencedRelation: "teams"
      referencedColumns: ["id"]
    }
                  ]
                },"competition_finalizations": {
                  Row: {
                    "active_judge_count": number,"actor_user_id": string,"finalist_count": number,"finalized_at": string,"id": string,"p_max": number,"p_min": number
                  }
                  ComputedFields: never
                  Insert: {
                    "active_judge_count": number,"actor_user_id": string,"finalist_count": number,"finalized_at"?: string,"id"?: string,"p_max": number,"p_min": number
                  }
                  Update: {
                    "active_judge_count"?: number,"actor_user_id"?: string,"finalist_count"?: number,"finalized_at"?: string,"id"?: string,"p_max"?: number,"p_min"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "competition_finalizations_actor_user_id_fkey"
      columns: ["actor_user_id"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    }
                  ]
                },"event_state": {
                  Row: {
                    "active_pitch_startup_id": string | null,"completed_pitch_startup_ids": (string)[],"id": number,"phase": string,"pitch_ends_at": string | null,"pitch_sequence_position": number,"pitch_stage": string,"pitch_started_at": string | null,"r1_advance_limit": number,"r1_current_turn": number,"r2_advance_limit": number,"r2_submission_ends_at": string | null,"turn_ends_at": string | null,"updated_at": string,"wallets_frozen": boolean
                  }
                  ComputedFields: never
                  Insert: {
                    "active_pitch_startup_id"?: string | null,"completed_pitch_startup_ids"?: (string)[],"id"?: number,"phase"?: string,"pitch_ends_at"?: string | null,"pitch_sequence_position"?: number,"pitch_stage"?: string,"pitch_started_at"?: string | null,"r1_advance_limit"?: number,"r1_current_turn"?: number,"r2_advance_limit"?: number,"r2_submission_ends_at"?: string | null,"turn_ends_at"?: string | null,"updated_at"?: string,"wallets_frozen"?: boolean
                  }
                  Update: {
                    "active_pitch_startup_id"?: string | null,"completed_pitch_startup_ids"?: (string)[],"id"?: number,"phase"?: string,"pitch_ends_at"?: string | null,"pitch_sequence_position"?: number,"pitch_stage"?: string,"pitch_started_at"?: string | null,"r1_advance_limit"?: number,"r1_current_turn"?: number,"r2_advance_limit"?: number,"r2_submission_ends_at"?: string | null,"turn_ends_at"?: string | null,"updated_at"?: string,"wallets_frozen"?: boolean
                  }
                  Relationships: [
                    {
      foreignKeyName: "fk_event_state_active_pitch_startup"
      columns: ["active_pitch_startup_id"]
isOneToOne: false
      referencedRelation: "startups"
      referencedColumns: ["id"]
    }
                  ]
                },"event_state_transitions": {
                  Row: {
                    "actor_user_id": string,"created_at": string,"from_phase": string,"id": string,"metadata": Json | null,"to_phase": string
                  }
                  ComputedFields: never
                  Insert: {
                    "actor_user_id": string,"created_at"?: string,"from_phase": string,"id"?: string,"metadata"?: Json | null,"to_phase": string
                  }
                  Update: {
                    "actor_user_id"?: string,"created_at"?: string,"from_phase"?: string,"id"?: string,"metadata"?: Json | null,"to_phase"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "event_state_transitions_actor_user_id_fkey"
      columns: ["actor_user_id"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    }
                  ]
                },"final_results": {
                  Row: {
                    "assessment_band": string,"available_ec": number,"domain": string,"final_rank": number,"finalized_at": string,"grand_total": number,"invested_ec": number,"investment_strategy_score": number,"judge_dossier_score": number,"performance_multiplier": number,"performance_score": number,"portfolio_bonus": number,"portfolio_value": number,"r2_exec_avg": number,"r2_proto_avg": number,"round1_score": number,"round2_score": number,"round3_pitch_score": number,"startup_id": string,"startup_name": string,"team_id": string,"team_name": string
                  }
                  ComputedFields: never
                  Insert: {
                    "assessment_band": string,"available_ec": number,"domain": string,"final_rank": number,"finalized_at"?: string,"grand_total": number,"invested_ec": number,"investment_strategy_score": number,"judge_dossier_score": number,"performance_multiplier": number,"performance_score": number,"portfolio_bonus": number,"portfolio_value": number,"r2_exec_avg": number,"r2_proto_avg": number,"round1_score": number,"round2_score": number,"round3_pitch_score": number,"startup_id": string,"startup_name": string,"team_id": string,"team_name": string
                  }
                  Update: {
                    "assessment_band"?: string,"available_ec"?: number,"domain"?: string,"final_rank"?: number,"finalized_at"?: string,"grand_total"?: number,"invested_ec"?: number,"investment_strategy_score"?: number,"judge_dossier_score"?: number,"performance_multiplier"?: number,"performance_score"?: number,"portfolio_bonus"?: number,"portfolio_value"?: number,"r2_exec_avg"?: number,"r2_proto_avg"?: number,"round1_score"?: number,"round2_score"?: number,"round3_pitch_score"?: number,"startup_id"?: string,"startup_name"?: string,"team_id"?: string,"team_name"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "final_results_startup_id_fkey"
      columns: ["startup_id"]
isOneToOne: false
      referencedRelation: "startups"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "final_results_team_id_fkey"
      columns: ["team_id"]
isOneToOne: true
      referencedRelation: "teams"
      referencedColumns: ["id"]
    }
                  ]
                },"judge_scores": {
                  Row: {
                    "criteria_json": NonNullable<Json>,"id": string,"judge_id": string,"round_section": string,"team_id": string,"total_score": number,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "criteria_json": NonNullable<Json>,"id"?: string,"judge_id": string,"round_section": string,"team_id": string,"total_score": number,"updated_at"?: string
                  }
                  Update: {
                    "criteria_json"?: NonNullable<Json>,"id"?: string,"judge_id"?: string,"round_section"?: string,"team_id"?: string,"total_score"?: number,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "judge_scores_judge_id_fkey"
      columns: ["judge_id"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "judge_scores_team_id_fkey"
      columns: ["team_id"]
isOneToOne: false
      referencedRelation: "teams"
      referencedColumns: ["id"]
    }
                  ]
                },"market_events": {
                  Row: {
                    "body": string,"event_type": string,"headline": string,"id": string,"published_at": string,"sector_tag": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "body": string,"event_type": string,"headline": string,"id"?: string,"published_at"?: string,"sector_tag"?: string | null
                  }
                  Update: {
                    "body"?: string,"event_type"?: string,"headline"?: string,"id"?: string,"published_at"?: string,"sector_tag"?: string | null
                  }
                  Relationships: [
                    
                  ]
                },"offers": {
                  Row: {
                    "amount_ec": number,"created_at": string,"id": string,"idempotency_key": string | null,"investor_team_id": string,"rationale_text": string,"requested_equity_pct": number,"status": string,"target_startup_id": string,"target_team_id": string,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "amount_ec": number,"created_at"?: string,"id"?: string,"idempotency_key"?: string | null,"investor_team_id": string,"rationale_text": string,"requested_equity_pct": number,"status"?: string,"target_startup_id": string,"target_team_id": string,"updated_at"?: string
                  }
                  Update: {
                    "amount_ec"?: number,"created_at"?: string,"id"?: string,"idempotency_key"?: string | null,"investor_team_id"?: string,"rationale_text"?: string,"requested_equity_pct"?: number,"status"?: string,"target_startup_id"?: string,"target_team_id"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "offers_investor_team_id_fkey"
      columns: ["investor_team_id"]
isOneToOne: false
      referencedRelation: "teams"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "offers_target_startup_id_fkey"
      columns: ["target_startup_id"]
isOneToOne: false
      referencedRelation: "startups"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "offers_target_team_id_fkey"
      columns: ["target_team_id"]
isOneToOne: false
      referencedRelation: "teams"
      referencedColumns: ["id"]
    }
                  ]
                },"profiles": {
                  Row: {
                    "created_at": string,"full_name": string | null,"id": string,"system_role": string,"team_id": string | null,"team_role": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "created_at"?: string,"full_name"?: string | null,"id": string,"system_role"?: string,"team_id"?: string | null,"team_role"?: string | null
                  }
                  Update: {
                    "created_at"?: string,"full_name"?: string | null,"id"?: string,"system_role"?: string,"team_id"?: string | null,"team_role"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "profiles_team_id_fkey"
      columns: ["team_id"]
isOneToOne: false
      referencedRelation: "teams"
      referencedColumns: ["id"]
    }
                  ]
                },"r1_finalizations": {
                  Row: {
                    "actor_user_id": string,"advance_limit": number,"bankrupt_count": number,"eliminated_by_rank_count": number,"entrant_count": number,"finalized_at": string,"id": string,"qualified_count": number,"survivor_count": number
                  }
                  ComputedFields: never
                  Insert: {
                    "actor_user_id": string,"advance_limit": number,"bankrupt_count": number,"eliminated_by_rank_count": number,"entrant_count": number,"finalized_at"?: string,"id"?: string,"qualified_count": number,"survivor_count": number
                  }
                  Update: {
                    "actor_user_id"?: string,"advance_limit"?: number,"bankrupt_count"?: number,"eliminated_by_rank_count"?: number,"entrant_count"?: number,"finalized_at"?: string,"id"?: string,"qualified_count"?: number,"survivor_count"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "r1_finalizations_actor_user_id_fkey"
      columns: ["actor_user_id"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    }
                  ]
                },"r1_scenarios": {
                  Row: {
                    "ceo_payload": NonNullable<Json>,"cfo_payload": NonNullable<Json>,"cmo_payload": NonNullable<Json>,"cto_payload": NonNullable<Json>,"debrief_summary": string,"duration_sec": number,"resolution_rules": NonNullable<Json>,"scenario_type": string,"title": string,"turn_number": number
                  }
                  ComputedFields: never
                  Insert: {
                    "ceo_payload": NonNullable<Json>,"cfo_payload": NonNullable<Json>,"cmo_payload": NonNullable<Json>,"cto_payload": NonNullable<Json>,"debrief_summary": string,"duration_sec"?: number,"resolution_rules": NonNullable<Json>,"scenario_type": string,"title": string,"turn_number": number
                  }
                  Update: {
                    "ceo_payload"?: NonNullable<Json>,"cfo_payload"?: NonNullable<Json>,"cmo_payload"?: NonNullable<Json>,"cto_payload"?: NonNullable<Json>,"debrief_summary"?: string,"duration_sec"?: number,"resolution_rules"?: NonNullable<Json>,"scenario_type"?: string,"title"?: string,"turn_number"?: number
                  }
                  Relationships: [
                    
                  ]
                },"r1_submissions": {
                  Row: {
                    "ceo_locked_at": string | null,"cosigned_at": string | null,"cosigned_by": string | null,"created_at": string,"decision_payload": NonNullable<Json>,"id": string,"outcome_deltas": Json | null,"resolved_at": string | null,"team_id": string,"time_remaining_ms": number,"turn_number": number
                  }
                  ComputedFields: never
                  Insert: {
                    "ceo_locked_at"?: string | null,"cosigned_at"?: string | null,"cosigned_by"?: string | null,"created_at"?: string,"decision_payload": NonNullable<Json>,"id"?: string,"outcome_deltas"?: Json | null,"resolved_at"?: string | null,"team_id": string,"time_remaining_ms"?: number,"turn_number": number
                  }
                  Update: {
                    "ceo_locked_at"?: string | null,"cosigned_at"?: string | null,"cosigned_by"?: string | null,"created_at"?: string,"decision_payload"?: NonNullable<Json>,"id"?: string,"outcome_deltas"?: Json | null,"resolved_at"?: string | null,"team_id"?: string,"time_remaining_ms"?: number,"turn_number"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "r1_submissions_cosigned_by_fkey"
      columns: ["cosigned_by"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "r1_submissions_team_id_fkey"
      columns: ["team_id"]
isOneToOne: false
      referencedRelation: "teams"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "r1_submissions_turn_number_fkey"
      columns: ["turn_number"]
isOneToOne: false
      referencedRelation: "r1_scenarios"
      referencedColumns: ["turn_number"]
    }
                  ]
                },"r2_finalizations": {
                  Row: {
                    "active_judge_count": number,"actor_user_id": string,"advance_limit": number,"completed_scorecard_count": number,"eliminated_count": number,"finalized_at": string,"id": string,"incomplete_team_count": number,"judgeable_team_count": number,"qualified_count": number,"required_scorecard_count": number
                  }
                  ComputedFields: never
                  Insert: {
                    "active_judge_count": number,"actor_user_id": string,"advance_limit": number,"completed_scorecard_count": number,"eliminated_count": number,"finalized_at"?: string,"id"?: string,"incomplete_team_count": number,"judgeable_team_count": number,"qualified_count": number,"required_scorecard_count": number
                  }
                  Update: {
                    "active_judge_count"?: number,"actor_user_id"?: string,"advance_limit"?: number,"completed_scorecard_count"?: number,"eliminated_count"?: number,"finalized_at"?: string,"id"?: string,"incomplete_team_count"?: number,"judgeable_team_count"?: number,"qualified_count"?: number,"required_scorecard_count"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "r2_finalizations_actor_user_id_fkey"
      columns: ["actor_user_id"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    }
                  ]
                },"r2_results": {
                  Row: {
                    "cumulative_r2": number,"finalized_at": string,"is_ready": boolean,"qualification_status": string,"rank": number | null,"round1_normalized_score": number,"round2_score": number,"team_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "cumulative_r2": number,"finalized_at"?: string,"is_ready": boolean,"qualification_status": string,"rank"?: number | null,"round1_normalized_score": number,"round2_score"?: number,"team_id": string
                  }
                  Update: {
                    "cumulative_r2"?: number,"finalized_at"?: string,"is_ready"?: boolean,"qualification_status"?: string,"rank"?: number | null,"round1_normalized_score"?: number,"round2_score"?: number,"team_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "r2_results_team_id_fkey"
      columns: ["team_id"]
isOneToOne: true
      referencedRelation: "teams"
      referencedColumns: ["id"]
    }
                  ]
                },"r3_pitch_sequence": {
                  Row: {
                    "generated_at": string,"seed_reference": string,"sequence_position": number,"startup_id": string,"team_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "generated_at"?: string,"seed_reference": string,"sequence_position": number,"startup_id": string,"team_id": string
                  }
                  Update: {
                    "generated_at"?: string,"seed_reference"?: string,"sequence_position"?: number,"startup_id"?: string,"team_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "r3_pitch_sequence_startup_id_fkey"
      columns: ["startup_id"]
isOneToOne: true
      referencedRelation: "startups"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "r3_pitch_sequence_team_id_fkey"
      columns: ["team_id"]
isOneToOne: true
      referencedRelation: "teams"
      referencedColumns: ["id"]
    }
                  ]
                },"r3_wallet_initializations": {
                  Row: {
                    "actor_user_id": string,"finalist_count": number,"id": string,"initialized_at": string,"wallet_amount_ec": number
                  }
                  ComputedFields: never
                  Insert: {
                    "actor_user_id": string,"finalist_count": number,"id"?: string,"initialized_at"?: string,"wallet_amount_ec": number
                  }
                  Update: {
                    "actor_user_id"?: string,"finalist_count"?: number,"id"?: string,"initialized_at"?: string,"wallet_amount_ec"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "r3_wallet_initializations_actor_user_id_fkey"
      columns: ["actor_user_id"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    }
                  ]
                },"startups": {
                  Row: {
                    "assessment_band": string | null,"concept_json": NonNullable<Json>,"created_at": string,"deck_url": string | null,"demo_url": string | null,"id": string,"max_equity_pct": number,"min_investment_ec": number,"multiplier": number,"name": string,"post_money_val": number | null,"pre_money_val": number,"remaining_equity_pct": number,"tagline": string | null,"team_id": string,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "assessment_band"?: string | null,"concept_json": NonNullable<Json>,"created_at"?: string,"deck_url"?: string | null,"demo_url"?: string | null,"id"?: string,"max_equity_pct": number,"min_investment_ec": number,"multiplier"?: number,"name": string,"post_money_val"?: never,"pre_money_val": number,"remaining_equity_pct": number,"tagline"?: string | null,"team_id": string,"updated_at"?: string
                  }
                  Update: {
                    "assessment_band"?: string | null,"concept_json"?: NonNullable<Json>,"created_at"?: string,"deck_url"?: string | null,"demo_url"?: string | null,"id"?: string,"max_equity_pct"?: number,"min_investment_ec"?: number,"multiplier"?: number,"name"?: string,"post_money_val"?: never,"pre_money_val"?: number,"remaining_equity_pct"?: number,"tagline"?: string | null,"team_id"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "startups_team_id_fkey"
      columns: ["team_id"]
isOneToOne: true
      referencedRelation: "teams"
      referencedColumns: ["id"]
    }
                  ]
                },"teams": {
                  Row: {
                    "available_ec": number,"created_at": string,"domain": string,"final_portfolio_value": number,"id": string,"name": string,"r1_avg_time_rem_ms": number,"r1_equity": number,"r1_normalized_score": number,"r1_rank": number | null,"r1_runway": number,"r1_stability": number,"r1_survival_score": number,"r1_users": number,"reserved_ec": number,"status": string,"team_code": string
                  }
                  ComputedFields: never
                  Insert: {
                    "available_ec"?: number,"created_at"?: string,"domain": string,"final_portfolio_value"?: number,"id"?: string,"name": string,"r1_avg_time_rem_ms"?: number,"r1_equity"?: number,"r1_normalized_score"?: number,"r1_rank"?: number | null,"r1_runway"?: number,"r1_stability"?: number,"r1_survival_score"?: number,"r1_users"?: number,"reserved_ec"?: number,"status"?: string,"team_code": string
                  }
                  Update: {
                    "available_ec"?: number,"created_at"?: string,"domain"?: string,"final_portfolio_value"?: number,"id"?: string,"name"?: string,"r1_avg_time_rem_ms"?: number,"r1_equity"?: number,"r1_normalized_score"?: number,"r1_rank"?: number | null,"r1_runway"?: number,"r1_stability"?: number,"r1_survival_score"?: number,"r1_users"?: number,"reserved_ec"?: number,"status"?: string,"team_code"?: string
                  }
                  Relationships: [
                    
                  ]
                },"transactions_ledger": {
                  Row: {
                    "amount_ec": number,"approved_by": string,"created_at": string,"equity_pct": number | null,"id": string,"investor_team_id": string,"notes": string | null,"offer_id": string | null,"target_startup_id": string | null,"tx_type": string
                  }
                  ComputedFields: never
                  Insert: {
                    "amount_ec": number,"approved_by"?: string,"created_at"?: string,"equity_pct"?: number | null,"id"?: string,"investor_team_id": string,"notes"?: string | null,"offer_id"?: string | null,"target_startup_id"?: string | null,"tx_type"?: string
                  }
                  Update: {
                    "amount_ec"?: number,"approved_by"?: string,"created_at"?: string,"equity_pct"?: number | null,"id"?: string,"investor_team_id"?: string,"notes"?: string | null,"offer_id"?: string | null,"target_startup_id"?: string | null,"tx_type"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "transactions_ledger_investor_team_id_fkey"
      columns: ["investor_team_id"]
isOneToOne: false
      referencedRelation: "teams"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "transactions_ledger_offer_id_fkey"
      columns: ["offer_id"]
isOneToOne: false
      referencedRelation: "offers"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "transactions_ledger_target_startup_id_fkey"
      columns: ["target_startup_id"]
isOneToOne: false
      referencedRelation: "startups"
      referencedColumns: ["id"]
    }
                  ]
                }
          }
          Views: {
            [_ in never]: never
          }
          Functions: {
            "_close_active_pitch_slot":
{ Args: { "p_startup_id": string }; Returns: Json
                           },
"_execute_freeze_and_reconcile":
{ Args: { "p_actor_user_id": string }; Returns: Json
                           },
"accept_investment_offer":
{ Args: { "p_offer_id": string }; Returns: Json
                           },
"admin_control_arena_pitch":
{ Args: { "p_action": string,"p_startup_id"?: string }; Returns: Json
                           },
"compute_startup_readiness":
{ Args: { "p_concept_json": Json,"p_deck_url": string,"p_demo_url": string,"p_max_equity_pct": number,"p_min_investment_ec": number,"p_name": string,"p_pre_money_val": number,"p_tagline": string }; Returns: string
                           },
"cosign_r1_decision":
{ Args: { "p_turn": number }; Returns: Json
                           },
"current_system_role":
{ Args: Record<PropertyKey, never>; Returns: string
                           },
"current_team_id":
{ Args: Record<PropertyKey, never>; Returns: string
                           },
"finalize_competition_results":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"finalize_round_one":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"finalize_round_two":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"freeze_and_reconcile_market":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_admin_control_tower_snapshot":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_admin_judging_matrix":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_admin_market_summary":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_arena_snapshot":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_event_snapshot":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_final_leaderboard":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_judge_round_three_workspace":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_judge_round_two_workspace":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_my_round_three_offers":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_my_round_three_wallet":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_my_round_two_startup":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_my_turn_view":
{ Args: { "p_turn": number }; Returns: Json
                           },
"get_r1_results":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_r1_team_vitals":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_r1_turn_debrief":
{ Args: { "p_turn": number }; Returns: Json
                           },
"get_round_two_judgeable_startups":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_round_two_readiness":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_round_two_results":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_team_role_availability":
{ Args: { "p_team_code": string }; Returns: Json
                           },
"initialize_r3_pitch_sequence":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"initialize_round_three_wallets":
{ Args: { "p_wallet_amount_ec"?: number }; Returns: Json
                           },
"is_safe_http_url":
{ Args: { "p_url": string }; Returns: boolean
                           },
"join_team_and_claim_role":
{ Args: { "p_team_code": string,"p_team_role": string }; Returns: Json
                           },
"place_investment_offer":
{ Args: { "p_amount_ec": number,"p_idempotency_key"?: string,"p_rationale_text": string,"p_requested_equity_pct": number,"p_target_startup_id": string }; Returns: Json
                           },
"resolve_r1_turn":
{ Args: { "p_turn": number }; Returns: Json
                           },
"set_pitch_state":
{ Args: { "p_ends_at": string,"p_stage": string,"p_startup_id": string }; Returns: Json
                           },
"set_r1_turn_state":
{ Args: { "p_turn_ends_at": string,"p_turn_number": number }; Returns: Json
                           },
"set_r2_deadline":
{ Args: { "p_ends_at": string }; Returns: Json
                           },
"set_startup_assessment_band":
{ Args: { "p_assessment_band": string,"p_startup_id": string }; Returns: Json
                           },
"submit_r1_decision":
{ Args: { "p_decision": Json,"p_turn": number }; Returns: Json
                           },
"submit_round_three_score":
{ Args: { "p_dossier_score": number,"p_performance_score": number,"p_pitch_score": number,"p_team_id": string }; Returns: Json
                           },
"submit_round_two_score":
{ Args: { "p_business": number,"p_execution": number,"p_finance": number,"p_pitch": number,"p_prototype": number,"p_team_id": string }; Returns: Json
                           },
"transition_event_phase":
{ Args: { "p_target_phase": string }; Returns: Json
                           },
"upsert_round_two_startup":
{ Args: { "p_deck_url": string,"p_demo_url": string,"p_description": string,"p_max_equity_pct": number,"p_min_investment_ec": number,"p_name": string,"p_pre_money_val": number,"p_tagline": string }; Returns: Json
                           },
"withdraw_or_reject_offer":
{ Args: { "p_offer_id": string }; Returns: Json
                           }
          }
          Enums: {
            [_ in never]: never
          }
          CompositeTypes: {
            [_ in never]: never
          }
        }
}

type DatabaseWithoutInternals = Omit<Database, '__InternalSupabase'>

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
  ? (DefaultSchema["Tables"] & DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
      Row: infer R
    }
    ? R
    : never
  : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
  ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
      Insert: infer I
    }
    ? I
    : never
  : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
  ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
      Update: infer U
    }
    ? U
    : never
  : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never = never
> = DefaultSchemaEnumNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
  ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
  : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never = never
> = PublicCompositeTypeNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
  ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
  : never

export const Constants = {
  "graphql_public": {
          Enums: {
            
          }
        },"public": {
          Enums: {
            
          }
        }
} as const
