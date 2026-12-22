--
-- PostgreSQL database dump
--

\restrict Llz1xC1CMVh0vkPH1ge0zOabvFgMee36X3YrulfrnKkBNIJJRjFBAWfrpcf5vVA

-- Dumped from database version 18.6
-- Dumped by pg_dump version 18.6

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: backtest_predictions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.backtest_predictions (
    player_id integer,
    target_gameweek integer,
    actual_points integer,
    model_version text,
    expected_points double precision
);


--
-- Name: fixtures; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.fixtures (
    fixture_id integer NOT NULL,
    gameweek smallint,
    kickoff_time timestamp with time zone,
    team_h smallint,
    team_a smallint,
    team_h_difficulty smallint,
    team_a_difficulty smallint,
    team_h_score smallint,
    team_a_score smallint,
    finished boolean DEFAULT false
);


--
-- Name: manager_gameweek_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.manager_gameweek_history (
    manager_id integer NOT NULL,
    gameweek smallint NOT NULL,
    points smallint,
    total_points integer,
    overall_rank integer,
    bank integer,
    team_value integer,
    event_transfers smallint,
    event_transfers_cost smallint,
    chip_used text
);


--
-- Name: managers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.managers (
    manager_id integer NOT NULL,
    manager_name text,
    team_name text
);


--
-- Name: player_gameweek_stats; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.player_gameweek_stats (
    player_id integer NOT NULL,
    gameweek smallint NOT NULL,
    fixture_id integer NOT NULL,
    minutes smallint DEFAULT 0,
    goals_scored smallint DEFAULT 0,
    assists smallint DEFAULT 0,
    clean_sheets smallint DEFAULT 0,
    goals_conceded smallint DEFAULT 0,
    own_goals smallint DEFAULT 0,
    penalties_saved smallint DEFAULT 0,
    penalties_missed smallint DEFAULT 0,
    yellow_cards smallint DEFAULT 0,
    red_cards smallint DEFAULT 0,
    saves smallint DEFAULT 0,
    bonus smallint DEFAULT 0,
    bps smallint DEFAULT 0,
    clearances_blocks_interceptions smallint DEFAULT 0,
    tackles smallint DEFAULT 0,
    recoveries smallint DEFAULT 0,
    defensive_contribution smallint DEFAULT 0,
    expected_goals numeric(5,2),
    expected_assists numeric(5,2),
    expected_goal_involvements numeric(5,2),
    expected_goals_conceded numeric(5,2),
    total_points smallint DEFAULT 0,
    value integer,
    transfers_in integer,
    transfers_out integer,
    was_home boolean,
    starts smallint,
    selected integer,
    opponent_team smallint,
    influence numeric(6,1),
    creativity numeric(6,1),
    threat numeric(6,1),
    ict_index numeric(5,1),
    transfers_balance integer
);


--
-- Name: players; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.players (
    player_id integer NOT NULL,
    first_name text,
    second_name text,
    web_name text NOT NULL,
    team_id smallint,
    element_type smallint NOT NULL,
    now_cost integer,
    status character varying(1),
    chance_of_playing_next_round smallint,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: predictions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.predictions (
    target_gameweek integer NOT NULL,
    player_id integer NOT NULL,
    model_version text NOT NULL,
    expected_points double precision,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: raw_snapshots; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.raw_snapshots (
    id bigint NOT NULL,
    endpoint text NOT NULL,
    gameweek smallint,
    fetched_at timestamp with time zone DEFAULT now() NOT NULL,
    payload jsonb NOT NULL
);


--
-- Name: raw_snapshots_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.raw_snapshots_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: raw_snapshots_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.raw_snapshots_id_seq OWNED BY public.raw_snapshots.id;


--
-- Name: teams; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.teams (
    team_id smallint NOT NULL,
    name text NOT NULL,
    short_name character varying(3) NOT NULL,
    strength smallint,
    strength_attack_home smallint,
    strength_attack_away smallint,
    strength_defence_home smallint,
    strength_defence_away smallint
);


--
-- Name: v_forecast; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_forecast AS
 SELECT pr.target_gameweek,
    pr.model_version,
    pr.player_id,
    p.web_name,
    p.team_id,
    p.element_type AS position_id,
    ((p.now_cost)::numeric / 10.0) AS price_m,
    p.status,
    p.chance_of_playing_next_round,
    pr.expected_points
   FROM (public.predictions pr
     JOIN public.players p USING (player_id));


--
-- Name: raw_snapshots id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raw_snapshots ALTER COLUMN id SET DEFAULT nextval('public.raw_snapshots_id_seq'::regclass);


--
-- Name: fixtures fixtures_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.fixtures
    ADD CONSTRAINT fixtures_pkey PRIMARY KEY (fixture_id);


--
-- Name: manager_gameweek_history manager_gameweek_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manager_gameweek_history
    ADD CONSTRAINT manager_gameweek_history_pkey PRIMARY KEY (manager_id, gameweek);


--
-- Name: managers managers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.managers
    ADD CONSTRAINT managers_pkey PRIMARY KEY (manager_id);


--
-- Name: player_gameweek_stats player_gameweek_stats_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.player_gameweek_stats
    ADD CONSTRAINT player_gameweek_stats_pkey PRIMARY KEY (player_id, fixture_id);


--
-- Name: players players_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.players
    ADD CONSTRAINT players_pkey PRIMARY KEY (player_id);


--
-- Name: predictions predictions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.predictions
    ADD CONSTRAINT predictions_pkey PRIMARY KEY (target_gameweek, player_id, model_version);


--
-- Name: raw_snapshots raw_snapshots_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raw_snapshots
    ADD CONSTRAINT raw_snapshots_pkey PRIMARY KEY (id);


--
-- Name: teams teams_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teams
    ADD CONSTRAINT teams_pkey PRIMARY KEY (team_id);


--
-- Name: idx_fixtures_gameweek; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_fixtures_gameweek ON public.fixtures USING btree (gameweek);


--
-- Name: idx_pgs_gameweek; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_pgs_gameweek ON public.player_gameweek_stats USING btree (gameweek);


--
-- Name: idx_pgs_player; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_pgs_player ON public.player_gameweek_stats USING btree (player_id);


--
-- Name: idx_players_position; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_players_position ON public.players USING btree (element_type);


--
-- Name: idx_players_team; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_players_team ON public.players USING btree (team_id);


--
-- Name: idx_raw_snapshots_endpoint_gw; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_raw_snapshots_endpoint_gw ON public.raw_snapshots USING btree (endpoint, gameweek);


--
-- Name: idx_raw_snapshots_payload; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_raw_snapshots_payload ON public.raw_snapshots USING gin (payload);


--
-- Name: fixtures fixtures_team_a_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.fixtures
    ADD CONSTRAINT fixtures_team_a_fkey FOREIGN KEY (team_a) REFERENCES public.teams(team_id);


--
-- Name: fixtures fixtures_team_h_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.fixtures
    ADD CONSTRAINT fixtures_team_h_fkey FOREIGN KEY (team_h) REFERENCES public.teams(team_id);


--
-- Name: manager_gameweek_history manager_gameweek_history_manager_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manager_gameweek_history
    ADD CONSTRAINT manager_gameweek_history_manager_id_fkey FOREIGN KEY (manager_id) REFERENCES public.managers(manager_id);


--
-- Name: player_gameweek_stats player_gameweek_stats_fixture_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.player_gameweek_stats
    ADD CONSTRAINT player_gameweek_stats_fixture_id_fkey FOREIGN KEY (fixture_id) REFERENCES public.fixtures(fixture_id);


--
-- Name: player_gameweek_stats player_gameweek_stats_player_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.player_gameweek_stats
    ADD CONSTRAINT player_gameweek_stats_player_id_fkey FOREIGN KEY (player_id) REFERENCES public.players(player_id);


--
-- Name: players players_team_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.players
    ADD CONSTRAINT players_team_id_fkey FOREIGN KEY (team_id) REFERENCES public.teams(team_id);


--
-- PostgreSQL database dump complete
--

\unrestrict Llz1xC1CMVh0vkPH1ge0zOabvFgMee36X3YrulfrnKkBNIJJRjFBAWfrpcf5vVA

