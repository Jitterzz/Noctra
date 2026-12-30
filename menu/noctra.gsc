/*
	NOCTRA
	A mod menu for Black Ops III Zombies, for the PS4 version on a jailbroken PS5.
	For solo, split screen and private games. It stays off in public matches.

	L2 + R3    open the menu
	L1 / R1    up / down (hold to go fast)
	Square     select
	R3         back, or close from the first page

	How this file is laid out
	  1. Start up and the intro
	  2. Looks and names
	  3. Buttons
	  4. Pages (everything you can pick)
	  5. What you see (drawing and animation)
	  6. What each option does

	The game stops with an error once a match has made 2048 different pieces of text,
	and there is no way to clear them. So every label in here is fixed text. Never build
	a label out of a number that changes.

	SPDX-License-Identifier: GPL-3.0-or-later
*/

#include scripts\codescripts\struct;
#include scripts\shared\callbacks_shared;
#include scripts\shared\clientfield_shared;
#include scripts\shared\system_shared;
#include scripts\shared\util_shared;
#include scripts\shared\array_shared;
#include scripts\shared\flag_shared;
#include scripts\shared\aat_shared;
#include scripts\shared\laststand_shared;
#include scripts\shared\ai\zombie_utility;
#include scripts\shared\ai\zombie_death;
#include scripts\zm\_zm;
#include scripts\zm\_zm_bgb;
#include scripts\zm\_zm_blockers;
#include scripts\zm\_zm_laststand;
#include scripts\zm\_zm_perks;
#include scripts\zm\_zm_power;
#include scripts\zm\_zm_powerups;
#include scripts\zm\_zm_score;
#include scripts\zm\_zm_utility;
#include scripts\zm\_zm_weapons;

#namespace noctra;

// ---------------------------------------------------------------------------
// 1. START UP AND THE INTRO
// ---------------------------------------------------------------------------

autoexec __init__system__()
{
	system::register( "noctra", ::__init__, undefined, undefined );
}

__init__()
{
	callback::on_start_gametype( ::init );
	callback::on_spawned( ::on_player_spawned );
}

init()
{
	load_layout();
	load_rgb();
	load_looks();
	load_main();
	load_names();
	load_lists();
	load_camos();
}

on_player_spawned()
{
	self endon( "disconnect" );

	if( !self IsHost() || isdefined( self.nx_ready ) )
		return;

	self.nx_ready = true;
	if( !SessionModeIsOnlineGame() || SessionModeIsPrivate() )
		self darken();
	level flag::wait_till( "initial_blackscreen_passed" );

	// other people's public games are left alone. A match on your own never counts as one
	if( SessionModeIsOnlineGame() && !SessionModeIsPrivate() && !level flag::get( "solo_game" ) )
	{
		self IPrintLnBold( "Noctra stays off in public matches" );
		return;
	}

	self set_defaults();
	self play_intro();

	self thread watch_buttons();
	self thread stop_at_game_end();
}

set_defaults()
{
	self.nx_open = false;
	self.nx_on = [];
	self.nx_val = [];
	self.nx_items = [];
	self.nx_stack = [];
	self.nx_index = 0;
	self.nx_main_index = 0;
	self.nx_top = 0;
	self.nx_hue = 0;
	self.nx_on[ "rgb" ] = true;

	self.nx_val[ "fov" ] = 80;
	self.nx_val[ "gunfov" ] = 0;
	self.nx_val[ "speed" ] = 1;
	self.nx_val[ "zspeed" ] = "normal";
	self.nx_val[ "zlimit" ] = 24;
	self.nx_val[ "gspeed" ] = 1;
	self.nx_val[ "bullets" ] = "normal";
	self.nx_val[ "look" ] = -1;
	self.nx_val[ "place" ] = "middle";
	self.nx_val[ "camo" ] = 0;
	self.nx_worn = [];

	self.nx_gunfov_start = dvar_number( "cg_fov", 80 );
}

// The intro plays once, when a match starts. A streak of light cuts across the dark, and the
// name lights up behind it: every letter comes together out of a red and a blue one, with the
// cut still glowing through it. A second streak takes the name away again. It is only flat
// boxes and the game's own letters, about four seconds, and L2 + R3 skips it.
play_intro()
{
	self endon( "disconnect" );
	white = ( 1, 1, 1 );
	self darken();
	self notify( "nx_intro_on" );

	letters = [];
	reds = [];
	blues = [];
	for( i = 0; i < level.nx_name.size; i++ )
	{
		letters[ i ] = self intro_letter( i, 22 );
		reds[ i ] = self intro_letter( i, 21 );
		reds[ i ].color = ( 1, 0.16, 0.36 );
		blues[ i ] = self intro_letter( i, 21 );
		blues[ i ].color = ( 0.1, 0.62, 1 );
	}

	// The cut through the name: twenty-four small steps, so close that they look like one line
	cut = [];
	for( i = 0; i < 24; i++ )
	{
		x = ( i - 11.5 ) * 9;
		cut[ i ] = self intro_box( x, 0 - x * 0.064, 10, 2, white, 0, 23 );
	}

	// The streak: bright at the front, longer and fainter toward the back
	streak = [];
	streak[ 0 ] = self intro_box( 0, 0, 26, 2, white, 0, 26 );
	streak[ 1 ] = self intro_box( 0, 0, 58, 2, white, 0, 25 );
	streak[ 2 ] = self intro_box( 0, 0, 110, 1, white, 0, 25 );
	streak[ 3 ] = self intro_box( 0, 0, 180, 1, white, 0, 25 );
	for( i = 0; i < streak.size; i++ )
		streak[ i ].alignx = "right";

	credit = self intro_text( 0, 42, "default", 1.3, 22 );
	credit SetText( "Made by Jitterz" );
	hint = self intro_text( 0, 198, "default", 1.1, 22 );
	hint SetText( "[{+speed_throw}] [{+melee}]  Open the menu" );
	hint.color = ( 0.72, 0.7, 0.68 );

	wait 0.3;
	self thread send_streak( streak );
	wait 0.2;
	for( i = 0; i < letters.size; i++ )
	{
		letters[ i ].color = white;
		letters[ i ].alpha = 1;
		letters[ i ] tint( level.nx_rgb[ ( self.nx_hue + i ) % 24 ], 0.45 );
		reds[ i ] split_to( -9, 0, 0.25 );
		blues[ i ] split_to( 9, 0, 0.25 );
		for( k = i * 4; k < i * 4 + 4; k++ )
		{
			cut[ k ].alpha = 1;
			cut[ k ] tint( ( 0, 0, 0 ), 0.5 );
		}
		wait 0.05;
	}

	// the colors keep moving while it stands there
	for( i = 0; i < 46 && !self wants_menu(); i++ )
	{
		if( i == 8 )
			credit fade_to( 1, 0.4 );
		if( i == 14 )
			hint fade_to( 1, 0.4 );
		if( i > 6 && i % 5 == 0 )
		{
			self.nx_hue = ( self.nx_hue + 23 ) % 24;
			for( k = 0; k < letters.size; k++ )
				letters[ k ] tint( level.nx_rgb[ ( self.nx_hue + k ) % 24 ], 0.3 );
		}
		wait 0.05;
	}

	if( self wants_menu() )
	{
		for( i = 0; i < self.nx_intro.size; i++ )
			self.nx_intro[ i ] fade_to( 0, 0.15 );
		wait 0.15;
		self clear_intro();
		return;
	}

	credit fade_to( 0, 0.2 );
	hint fade_to( 0, 0.2 );
	self thread send_streak( streak );
	wait 0.2;
	for( i = 0; i < letters.size; i++ )
	{
		letters[ i ].color = white;
		letters[ i ] fade_to( 0, 0.15 );
		reds[ i ] split_to( 0, -9, 0.2 );
		blues[ i ] split_to( 0, 9, 0.2 );
		wait 0.05;
	}

	wait 0.3;
	self.nx_dark fade_to( 0, 0.6 );
	wait 0.6;
	self clear_intro();
}

// the red and the blue letter slide in from both sides, or out again, and are gone
split_to( from, to, time )
{
	self.x = self.nx_home + from;
	self.alpha = 0.8;
	self MoveOverTime( time );
	self.x = self.nx_home + to;
	self fade_to( 0, time );
}

// L2 + R3, the same as for opening the menu
wants_menu()
{
	return self AdsButtonPressed() && self MeleeButtonPressed();
}

// From left to right along the cut. It passes a letter every 0.05 seconds.
send_streak( streak )
{
	self endon( "disconnect" );
	self endon( "nx_intro_over" );

	strong = StrTok( "1 0.5 0.35 0.2", " " );
	for( i = 0; i < streak.size; i++ )
	{
		e = streak[ i ];
		e.x = -220;
		e.y = 14;
		e.alpha = Float( strong[ i ] );
		e MoveOverTime( 0.6 );
		e.x = 212;
		e.y = -13.5;
	}
	wait 0.5;
	for( i = 0; i < streak.size; i++ )
		streak[ i ] fade_to( 0, 0.1 );
}

fade_to( alpha, time )
{
	self FadeOverTime( time );
	self.alpha = alpha;
}

// The game's own black screen comes first. Ours is already behind it, so you go straight
// from one to the other.
darken()
{
	if( isdefined( self.nx_dark ) )
		return;

	self.nx_intro = [];
	self.nx_dark = self intro_piece( 0, 0, ( 0, 0, 0 ), 1, 20 );
	self.nx_dark.archived = true;
	self.nx_dark.alignx = "left";
	self.nx_dark.aligny = "top";
	self.nx_dark.horzalign = "fullscreen";
	self.nx_dark.vertalign = "fullscreen";
	self.nx_dark SetShader( "black", 640, 480 );
	self thread never_stay_dark();
}

// if the match takes too long to start, the screen doesn't wait for the intro
never_stay_dark()
{
	self endon( "disconnect" );
	self endon( "nx_intro_on" );
	wait 40;
	self clear_intro();
}

clear_intro()
{
	self notify( "nx_intro_over" );
	for( i = 0; i < self.nx_intro.size; i++ )
		self.nx_intro[ i ] Destroy();
	self.nx_intro = [];
	self.nx_dark = undefined;
}

// Boxes go into the first lot of pieces and texts into the second, see new_piece
intro_box( x, y, wide, tall, color, alpha, sort )
{
	e = self intro_piece( x, y, color, alpha, sort );
	e.archived = true;
	e SetShader( "white", wide, tall );
	return e;
}

intro_letter( i, sort )
{
	e = self intro_text( ( i - 2.5 ) * 36, 0, "objective", 4, sort );
	e.nx_home = e.x;
	e SetText( level.nx_name[ i ] );
	return e;
}

intro_text( x, y, font, scale, sort )
{
	e = self intro_piece( x, y, ( 1, 1, 1 ), 0, sort );
	e.archived = false;
	e.font = font;
	e.fontscale = scale;
	return e;
}

intro_piece( x, y, color, alpha, sort )
{
	e = NewClientHudElem( self );
	e.alignx = "center";
	e.aligny = "middle";
	e.horzalign = "center";
	e.vertalign = "middle";
	e.x = x;
	e.y = y;
	e.color = color;
	e.alpha = alpha;
	e.sort = sort;
	e.foreground = true;
	e.hidewheninmenu = true;
	self.nx_intro[ self.nx_intro.size ] = e;
	return e;
}

// watch_buttons does the closing, so the menu is never taken away in the middle of something
stop_at_game_end()
{
	self endon( "disconnect" );
	level waittill( "end_game" );
	self.nx_ended = true;
}

// ---------------------------------------------------------------------------
// 2. LOOKS AND NAMES
// ---------------------------------------------------------------------------

// Where everything sits. The screen counts as 480 high here, and 0 is its middle.
load_layout()
{
	level.nx_wide = 204;
	level.nx_tall = 452;
	level.nx_shown = 15;
	level.nx_first = -118;
	level.nx_step = 21;

	level.nx_name = StrTok( "N O C T R A", " " );

	// the game turns these into pictures of the buttons
	level.nx_help = "[{+smoke}] [{+frag}]  Move      [{+activate}]  Select      [{+melee}]  Back";
}

// The rainbow, in 24 steps. All of them look equally bright, so nothing flickers.
load_rgb()
{
	level.nx_rgb = [];
	add_hue( ( 1, 0.39, 0.63 ) );
	add_hue( ( 1, 0.39, 0.48 ) );
	add_hue( ( 1, 0.41, 0.33 ) );
	add_hue( ( 1, 0.44, 0.08 ) );
	add_hue( ( 0.98, 0.49, 0 ) );
	add_hue( ( 0.92, 0.55, 0 ) );
	add_hue( ( 0.83, 0.61, 0 ) );
	add_hue( ( 0.73, 0.66, 0 ) );
	add_hue( ( 0.59, 0.71, 0 ) );
	add_hue( ( 0.41, 0.75, 0.12 ) );
	add_hue( ( 0, 0.77, 0.36 ) );
	add_hue( ( 0, 0.79, 0.52 ) );
	add_hue( ( 0, 0.79, 0.66 ) );
	add_hue( ( 0, 0.78, 0.8 ) );
	add_hue( ( 0, 0.76, 0.91 ) );
	add_hue( ( 0, 0.73, 1 ) );
	add_hue( ( 0, 0.69, 1 ) );
	add_hue( ( 0.24, 0.64, 1 ) );
	add_hue( ( 0.46, 0.6, 1 ) );
	add_hue( ( 0.61, 0.55, 1 ) );
	add_hue( ( 0.73, 0.51, 1 ) );
	add_hue( ( 0.83, 0.47, 0.98 ) );
	add_hue( ( 0.91, 0.43, 0.87 ) );
	add_hue( ( 0.97, 0.4, 0.76 ) );
}

add_hue( color )
{
	level.nx_rgb[ level.nx_rgb.size ] = color;
}

// The eight looks. Each has its own color for what is on, and for everything while RGB is off.
load_looks()
{
	level.nx_looks = [];
	add_look( "Embers", ( 1, 0.61, 0.32 ) );
	add_look( "Crimson", ( 1, 0.4, 0.42 ) );
	add_look( "Blood Moon", ( 1, 0.5, 0.34 ) );
	add_look( "Lightning", ( 0.49, 0.77, 1 ) );
	add_look( "Gold", ( 0.94, 0.78, 0.4 ) );
	add_look( "Violet Sky", ( 0.56, 0.9, 0.93 ) );
	add_look( "Boarded Window", ( 1, 0.74, 0.5 ) );
	add_look( "Jade Mist", ( 0.61, 0.91, 0.54 ) );
}

add_look( label, accent )
{
	look = SpawnStruct();
	look.label = label;
	look.accent = accent;
	level.nx_looks[ level.nx_looks.size ] = look;
}

// which look goes with the map you are on
map_look()
{
	switch( GetDvarString( "mapname" ) )
	{
		case "zm_stalingrad":
		case "zm_cosmodrome":
			return 0;
		case "zm_theater":
		case "zm_asylum":
			return 1;
		case "zm_factory":
		case "zm_tomb":
			return 2;
		case "zm_castle":
			return 3;
		case "zm_zod":
		case "zm_temple":
			return 4;
		case "zm_genesis":
		case "zm_moon":
			return 5;
		case "zm_prototype":
			return 6;
		case "zm_island":
		case "zm_sumpf":
			return 7;
	}

	return 2;
}

// The first page
load_main()
{
	level.nx_main = [];
	add_main( "Player", "player" );
	add_main( "Field of View", "fov" );
	add_main( "Weapons", "weapons" );
	add_main( "Camos", "camos" );
	add_main( "Perks", "perks" );
	add_main( "Power-Ups", "powerups" );
	add_main( "GobbleGums", "gums" );
	add_main( "Points", "points" );
	add_main( "Rounds", "rounds" );
	add_main( "Zombies", "zombies" );
	add_main( "Map", "map" );
	add_main( "Teleport", "teleport" );
	add_main( "Fun", "fun" );
	add_main( "Everyone", "everyone" );
	add_main( "Menu Look", "look" );
}

add_main( label, id )
{
	entry = SpawnStruct();
	entry.label = label;
	entry.id = id;
	level.nx_main[ level.nx_main.size ] = entry;
}

load_names()
{
	level.nx_names = [];

	level.nx_names[ "specialty_armorvest" ] = "Juggernog";
	level.nx_names[ "specialty_quickrevive" ] = "Quick Revive";
	level.nx_names[ "specialty_fastreload" ] = "Speed Cola";
	level.nx_names[ "specialty_doubletap2" ] = "Double Tap II";
	level.nx_names[ "specialty_staminup" ] = "Stamin-Up";
	level.nx_names[ "specialty_additionalprimaryweapon" ] = "Mule Kick";
	level.nx_names[ "specialty_deadshot" ] = "Deadshot Daiquiri";
	level.nx_names[ "specialty_widowswine" ] = "Widow's Wine";
	level.nx_names[ "specialty_electriccherry" ] = "Electric Cherry";

	level.nx_names[ "zm_aat_blast_furnace" ] = "Blast Furnace";
	level.nx_names[ "zm_aat_dead_wire" ] = "Dead Wire";
	level.nx_names[ "zm_aat_fire_works" ] = "Fire Works";
	level.nx_names[ "zm_aat_thunder_wall" ] = "Thunder Wall";
	level.nx_names[ "zm_aat_turned" ] = "Turned";

	level.nx_names[ "ray_gun" ] = "Ray Gun";
	level.nx_names[ "raygun_mark2" ] = "Ray Gun Mark II";
	level.nx_names[ "raygun_mark3" ] = "GKZ-45 Mk3";
	level.nx_names[ "tesla_gun" ] = "Wunderwaffe DG-2";
	level.nx_names[ "thundergun" ] = "Thundergun";
	level.nx_names[ "shrink_ray" ] = "31-79 JGb215";
	level.nx_names[ "microwavegundw" ] = "Zap Gun";
	level.nx_names[ "idgun" ] = "Apothicon Servant";
	level.nx_names[ "idgun_0" ] = "Apothicon Servant";
	level.nx_names[ "idgun_1" ] = "Apothicon Servant";
	level.nx_names[ "idgun_2" ] = "Apothicon Servant";
	level.nx_names[ "idgun_3" ] = "Apothicon Servant";
	level.nx_names[ "idgun_genesis_0" ] = "Apothicon Servant";
	level.nx_names[ "hero_mirg2000" ] = "KT-4";
	level.nx_names[ "elemental_bow" ] = "Wrath of the Ancients";
	level.nx_names[ "elemental_bow_storm" ] = "Storm Bow";
	level.nx_names[ "elemental_bow_rune_prison" ] = "Fire Bow";
	level.nx_names[ "elemental_bow_wolf_howl" ] = "Wolf Bow";
	level.nx_names[ "elemental_bow_demongate" ] = "Void Bow";
	level.nx_names[ "staff_fire" ] = "Staff of Fire";
	level.nx_names[ "staff_air" ] = "Staff of Wind";
	level.nx_names[ "staff_lightning" ] = "Staff of Lightning";
	level.nx_names[ "staff_water" ] = "Staff of Ice";

	level.nx_names[ "hero_annihilator" ] = "Annihilator";
	level.nx_names[ "hero_gravityspikes_melee" ] = "Ragnarok DG-4";
	level.nx_names[ "skull_gun" ] = "Skull of Nan Sapwe";
	level.nx_names[ "dragon_gauntlet_flamethrower" ] = "Gauntlet of Siegfried";

	level.nx_names[ "cymbal_monkey" ] = "Monkey Bombs";
	level.nx_names[ "octobomb" ] = "Li'l Arnies";
	level.nx_names[ "black_hole_bomb" ] = "Gersh Devices";
	level.nx_names[ "nesting_dolls" ] = "Matryoshka Dolls";
	level.nx_names[ "quantum_bomb" ] = "QEDs";
	level.nx_names[ "beacon" ] = "G-Strikes";
	level.nx_names[ "frag_grenade" ] = "Frag Grenades";
	level.nx_names[ "bouncingbetty" ] = "Trip Mines";

	level.nx_names[ "zod_riotshield" ] = "Shield";
	level.nx_names[ "castle_riotshield" ] = "Shield";
	level.nx_names[ "island_riotshield" ] = "Shield";
	level.nx_names[ "dragonshield" ] = "Shield";
	level.nx_names[ "tomb_shield" ] = "Shield";
	level.nx_names[ "zod_riotshield_upgraded" ] = "Upgraded Shield";
	level.nx_names[ "castle_riotshield_upgraded" ] = "Upgraded Shield";
	level.nx_names[ "dragonshield_upgraded" ] = "Upgraded Shield";
	level.nx_names[ "bowie_knife" ] = "Bowie Knife";

	// the ones that don't follow the usual name + _upgraded rule
	level.nx_packed = [];
	level.nx_packed[ "idgun_0" ] = "idgun_upgraded_0";
	level.nx_packed[ "idgun_1" ] = "idgun_upgraded_1";
	level.nx_packed[ "idgun_2" ] = "idgun_upgraded_2";
	level.nx_packed[ "idgun_3" ] = "idgun_upgraded_3";
}

// These lists cover every map. Pages only show what the map you are on has.
load_lists()
{
	level.nx_wonders = StrTok( "ray_gun raygun_mark2 raygun_mark3 tesla_gun thundergun shrink_ray microwavegundw idgun_0 idgun idgun_genesis_0 hero_mirg2000 elemental_bow elemental_bow_storm elemental_bow_rune_prison elemental_bow_wolf_howl elemental_bow_demongate staff_fire staff_air staff_lightning staff_water", " " );
	level.nx_specials = StrTok( "hero_annihilator hero_gravityspikes_melee skull_gun dragon_gauntlet_flamethrower", " " );
	level.nx_throws = StrTok( "cymbal_monkey octobomb black_hole_bomb nesting_dolls quantum_bomb beacon frag_grenade bouncingbetty", " " );
	level.nx_gear = StrTok( "zod_riotshield zod_riotshield_upgraded castle_riotshield castle_riotshield_upgraded island_riotshield dragonshield dragonshield_upgraded tomb_shield bowie_knife", " " );
	level.nx_shots = StrTok( "ray_gun raygun_mark2 raygun_mark3 tesla_gun thundergun launcher_standard", " " );

	level.nx_drops = [];
	add_drop( "full_ammo", "Max Ammo" );
	add_drop( "insta_kill", "Insta-Kill" );
	add_drop( "double_points", "Double Points" );
	add_drop( "nuke", "Nuke" );
	add_drop( "carpenter", "Carpenter" );
	add_drop( "fire_sale", "Fire Sale" );
	add_drop( "free_perk", "Free Perk" );
	add_drop( "minigun", "Death Machine" );
	add_drop( "bonus_points_player", "Bonus Points" );
	add_drop( "bonus_points_team", "Team Bonus Points" );
	add_drop( "zombie_blood", "Zombie Blood" );
	add_drop( "shield_charge", "Shield Charge" );
	add_drop( "ww_grenade", "Widow's Wine Grenades" );
	add_drop( "genesis_random_weapon", "Random Weapon" );

	level.nx_gums = [];
	add_gum( "perkaholic", "Perkaholic" );
	add_gum( "reign_drops", "Reign Drops" );
	add_gum( "round_robbin", "Round Robbin'" );
	add_gum( "shopping_free", "Shopping Free" );
	add_gum( "near_death_experience", "Near Death Experience" );
	add_gum( "killing_time", "Killing Time" );
	add_gum( "phoenix_up", "Phoenix Up" );
	add_gum( "self_medication", "Self Medication" );
	add_gum( "profit_sharing", "Profit Sharing" );
	add_gum( "head_drama", "Head Drama" );
	add_gum( "on_the_house", "On the House" );
	add_gum( "wall_power", "Wall Power" );
	add_gum( "crate_power", "Crate Power" );
	add_gum( "secret_shopper", "Secret Shopper" );
	add_gum( "unquenchable", "Unquenchable" );
	add_gum( "soda_fountain", "Soda Fountain" );
	add_gum( "undead_man_walking", "Undead Man Walking" );
	add_gum( "idle_eyes", "Idle Eyes" );
	add_gum( "power_vacuum", "Power Vacuum" );
	add_gum( "fatal_contraption", "Fatal Contraption" );
	add_gum( "licensed_contractor", "Licensed Contractor" );
	add_gum( "extra_credit", "Extra Credit" );
	add_gum( "kill_joy", "Kill Joy" );
	add_gum( "immolation_liquidation", "Immolation Liquidation" );
	add_gum( "dead_of_nuclear_winter", "Dead of Nuclear Winter" );
	add_gum( "cache_back", "Cache Back" );
	add_gum( "whos_keeping_score", "Who's Keeping Score?" );
	add_gum( "bullet_boost", "Bullet Boost" );
	add_gum( "im_feelin_lucky", "I'm Feelin' Lucky" );
	add_gum( "temporal_gift", "Temporal Gift" );
	add_gum( "aftertaste", "Aftertaste" );
	add_gum( "alchemical_antithesis", "Alchemical Antithesis" );
	add_gum( "always_done_swiftly", "Always Done Swiftly" );
	add_gum( "anywhere_but_here", "Anywhere But Here!" );
	add_gum( "armamental_accomplishment", "Armamental Accomplish." );
	add_gum( "arms_grace", "Arms Grace" );
	add_gum( "arsenal_accelerator", "Arsenal Accelerator" );
	add_gum( "board_games", "Board Games" );
	add_gum( "board_to_death", "Board to Death" );
	add_gum( "burned_out", "Burned Out" );
	add_gum( "coagulant", "Coagulant" );
	add_gum( "crawl_space", "Crawl Space" );
	add_gum( "danger_closest", "Danger Closest" );
	add_gum( "disorderly_combat", "Disorderly Combat" );
	add_gum( "ephemeral_enhancement", "Ephemeral Enhancement" );
	add_gum( "eye_candy", "Eye Candy" );
	add_gum( "fear_in_headlights", "Fear in Headlights" );
	add_gum( "firing_on_all_cylinders", "Firing on All Cylinders" );
	add_gum( "flavor_hexed", "Flavor Hexed" );
	add_gum( "impatient", "Impatient" );
	add_gum( "in_plain_sight", "In Plain Sight" );
	add_gum( "lucky_crit", "Lucky Crit" );
	add_gum( "mind_blown", "Mind Blown" );
	add_gum( "newtonian_negation", "Newtonian Negation" );
	add_gum( "now_you_see_me", "Now You See Me" );
	add_gum( "pop_shocks", "Pop Shocks" );
	add_gum( "projectile_vomiting", "Projectile Vomiting" );
	add_gum( "respin_cycle", "Respin Cycle" );
	add_gum( "slaughter_slide", "Slaughter Slide" );
	add_gum( "stock_option", "Stock Option" );
	add_gum( "sword_flay", "Sword Flay" );
	add_gum( "tone_death", "Tone Death" );
	add_gum( "unbearable", "Unbearable" );
}

add_drop( name, label )
{
	entry = SpawnStruct();
	entry.name = name;
	entry.label = label;
	level.nx_drops[ level.nx_drops.size ] = entry;
}

add_gum( name, label )
{
	entry = SpawnStruct();
	entry.name = "zm_bgb_" + name;
	entry.label = label;
	level.nx_gums[ level.nx_gums.size ] = entry;
}

// Every camo in the game, by the number BO3 knows it as
load_camos()
{
	level.nx_camos = [];
	add_camo( "mp", "Jungle Tech", 1 );
	add_camo( "mp", "Ash", 2 );
	add_camo( "mp", "Flectarn", 3 );
	add_camo( "mp", "Heat Stroke", 4 );
	add_camo( "mp", "Snow Job", 5 );
	add_camo( "mp", "Dante", 6 );
	add_camo( "mp", "Integer", 7 );
	add_camo( "mp", "6 Speed", 8 );
	add_camo( "mp", "Policia", 9 );
	add_camo( "mp", "Ardent", 10 );
	add_camo( "mp", "Burnt", 11 );
	add_camo( "mp", "Bliss", 12 );
	add_camo( "mp", "Battle", 13 );
	add_camo( "mp", "Chameleon", 14 );
	add_camo( "mp", "Gold", 15 );
	add_camo( "mp", "Diamond", 16 );
	add_camo( "mp", "Dark Matter", 17 );

	add_camo( "market", "Transgression", 36 );
	add_camo( "market", "Storm", 38 );
	add_camo( "market", "Wartorn", 39 );
	add_camo( "market", "Prestige", 40 );
	add_camo( "market", "Ice", 43 );
	add_camo( "market", "Dust", 44 );
	add_camo( "market", "Jungle Party", 46 );
	add_camo( "market", "Contrast", 47 );
	add_camo( "market", "Verde", 48 );
	add_camo( "market", "Firebrand", 49 );
	add_camo( "market", "Field", 50 );
	add_camo( "market", "Stealth", 51 );
	add_camo( "market", "Light", 52 );
	add_camo( "market", "Spark", 53 );
	add_camo( "market", "Timber", 54 );
	add_camo( "market", "Inferno", 55 );
	add_camo( "market", "Hallucination", 56 );
	add_camo( "market", "Pixel", 57 );
	add_camo( "market", "Royal", 58 );
	add_camo( "market", "Infrared", 59 );
	add_camo( "market", "Heat", 60 );
	add_camo( "market", "Violet", 61 );
	add_camo( "market", "Halcyon", 62 );
	add_camo( "market", "Gem", 63 );
	add_camo( "market", "Monochrome", 64 );
	add_camo( "market", "Sunshine", 65 );
	add_camo( "market", "Swindler", 66 );
	add_camo( "market", "Intensity", 68 );
	add_camo( "market", "Emergeon", 74 );
	add_camo( "market", "Haptic", 83 );

	add_camo( "extra", "Weaponized 115", 28 );
	add_camo( "extra", "Cyborg", 29 );
	add_camo( "extra", "Black Ops III", 27 );
	add_camo( "extra", "True Vet", 30 );
	add_camo( "extra", "Take Out", 33 );
	add_camo( "extra", "Nuk3town", 35 );
	add_camo( "extra", "C.O.D.E. Warriors", 67 );
	add_camo( "extra", "Bloody Valentine", 82 );
	add_camo( "extra", "COD XP", 89 );
	add_camo( "extra", "Underworld", 119 );
	add_camo( "extra", "Luck of the Irish", 131 );
	add_camo( "extra", "Cherry Fizz", 134 );
	add_camo( "extra", "Empire", 135 );
	add_camo( "extra", "Permafrost", 136 );
	add_camo( "extra", "Hive", 137 );
	add_camo( "extra", "Watermelon", 138 );

	add_camo( "zm", "Contagious", 22 );
	add_camo( "zm", "Fear", 23 );
	add_camo( "zm", "WMD", 24 );
	add_camo( "zm", "Red Hex", 25 );
	add_camo( "zm", "Ritual", 26 );
	add_camo( "zm", "Lucid", 126 );

	add_camo( "cp", "Arctic", 18 );
	add_camo( "cp", "Jungle", 19 );
	add_camo( "cp", "Huntsman", 20 );
	add_camo( "cp", "Woodlums", 21 );

	add_camo( "pap", "Etching", 42 );
	add_camo( "pap", "Topaz", 75 );
	add_camo( "pap", "Garnet", 76 );
	add_camo( "pap", "Sapphire", 77 );
	add_camo( "pap", "Emerald", 78 );
	add_camo( "pap", "Amethyst", 79 );
	add_camo( "pap", "Overgrowth", 81 );
	add_camo( "pap", "Dragon Fire", 84 );
	add_camo( "pap", "Dragon Fire 2", 85 );
	add_camo( "pap", "Dragon Fire 3", 86 );
	add_camo( "pap", "Dragon Fire 4", 87 );
	add_camo( "pap", "Dragon Fire 5", 88 );
	add_camo( "pap", "Into the Void", 121 );
	add_camo( "pap", "Cosmic", 122 );
	add_camo( "pap", "Revelations 3", 123 );
	add_camo( "pap", "Revelations 4", 124 );
	add_camo( "pap", "Revelations 5", 125 );
	add_camo( "pap", "Chronicles", 132 );
	add_camo( "pap", "Origins", 133 );
}

add_camo( group, label, number )
{
	entry = SpawnStruct();
	entry.group = group;
	entry.label = label;
	entry.number = number;
	level.nx_camos[ level.nx_camos.size ] = entry;
}

// ---------------------------------------------------------------------------
// 3. BUTTONS
// ---------------------------------------------------------------------------

watch_buttons()
{
	self endon( "disconnect" );

	while( true )
	{
		wait 0.05;

		if( isdefined( self.nx_ended ) || !IsAlive( self ) || self.sessionstate == "spectator" )
		{
			if( self.nx_open )
				self close_menu();
			if( isdefined( self.nx_ended ) )
				return;
			continue;
		}

		if( !self.nx_open )
		{
			if( self AdsButtonPressed() && self MeleeButtonPressed() )
			{
				self open_menu();
				self wait_for_release();
			}
			continue;
		}

		if( self SecondaryOffhandButtonPressed() )
			self roll_and_repeat( -1 );
		else if( self FragButtonPressed() )
			self roll_and_repeat( 1 );
		else if( self UseButtonPressed() )
		{
			self press_select();
			self wait_for_release();
		}
		else if( self MeleeButtonPressed() )
		{
			self go_back();
			self wait_for_release();
		}
	}
}

wait_for_release()
{
	while( self UseButtonPressed() || self MeleeButtonPressed() )
		wait 0.05;
}

// L1 is up and R1 is down
is_rolling( dir )
{
	if( dir < 0 )
		return self SecondaryOffhandButtonPressed();
	return self FragButtonPressed();
}

roll_and_repeat( dir )
{
	self roll( dir );
	held = 0;

	while( self is_rolling( dir ) )
	{
		wait 0.05;
		held++;

		if( held >= 8 && held % 2 == 0 )
			self roll( dir );
	}
}

// Keeps L1, R1, Square and R3 from throwing grenades, buying doors or knifing
// while the menu is up.
lock_controls()
{
	self AllowMelee( 0 );
	self DisableOffhandWeapons();
	self DisableOffhandSpecial();
	self DisableUsability();
}

unlock_controls()
{
	self AllowMelee( 1 );
	self EnableOffhandWeapons();
	self EnableOffhandSpecial();
	self EnableUsability();
}

unlock_when_released()
{
	self endon( "disconnect" );
	self wait_for_release();

	if( !self.nx_open )
		self unlock_controls();
}

// ---------------------------------------------------------------------------
// 4. PAGES
// ---------------------------------------------------------------------------

add_item( label, kind )
{
	item = SpawnStruct();
	item.label = label;
	item.kind = kind;
	self.nx_items[ self.nx_items.size ] = item;
	return item;
}

// opens another page
add_page( label, id, arg )
{
	item = self add_item( label, "page" );
	item.id = id;
	item.a = arg;
}

// does something once
add_act( label, fn, a, b )
{
	item = self add_item( label, "act" );
	item.fn = fn;
	item.a = a;
	item.b = b;
}

// on / off switch
add_tog( label, key, fn )
{
	item = self add_item( label, "tog" );
	item.key = key;
	item.fn = fn;
}

// one choice out of a list
add_pick( label, key, value, fn )
{
	item = self add_item( label, "pick" );
	item.key = key;
	item.a = value;
	item.fn = fn;
}

build_page( id, arg )
{
	self.nx_items = [];

	switch( id )
	{
		case "main":
			for( i = 0; i < level.nx_main.size; i++ )
				self add_page( level.nx_main[ i ].label, level.nx_main[ i ].id );
			break;

		case "player":
			self add_tog( "God Mode", "god", ::toggle_god );
			self add_tog( "Infinite Ammo", "ammo", ::toggle_ammo );
			self add_tog( "Infinite Special", "special", ::toggle_special );
			self add_tog( "Zombies Ignore Me", "ignore", ::toggle_ignore );
			self add_tog( "Noclip", "noclip", ::toggle_noclip );
			self add_page( "Move Speed", "speed" );
			self add_tog( "Super Jump", "jump", ::toggle_jump );
			self add_tog( "Moon Jump (Hold X)", "moon", ::toggle_moon );
			self add_tog( "Low Gravity", "gravity", ::toggle_gravity );
			self add_tog( "Third Person", "third", ::toggle_third );
			self add_tog( "Invisible", "ghost", ::toggle_ghost );
			self add_tog( "Auto Revive", "autorevive", ::toggle_autorevive );
			self add_tog( "Infinite Sprint", "sprint", ::toggle_sprint );
			self add_tog( "No Fall Damage", "nofall", ::toggle_nofall );
			self add_act( "Revive Me", ::revive_player, self );
			break;

		case "speed":
			self add_pick( "Normal", "speed", 1, ::set_speed );
			self add_pick( "A Little Faster", "speed", 1.25, ::set_speed );
			self add_pick( "Fast", "speed", 1.5, ::set_speed );
			self add_pick( "Double", "speed", 2, ::set_speed );
			self add_pick( "Triple", "speed", 3, ::set_speed );
			self add_pick( "Slow Walk", "speed", 0.5, ::set_speed );
			break;

		case "fov":
			self add_pick( "65", "fov", 65, ::set_fov );
			self add_pick( "70", "fov", 70, ::set_fov );
			self add_pick( "75", "fov", 75, ::set_fov );
			self add_pick( "80 (Console)", "fov", 80, ::set_fov );
			self add_pick( "85", "fov", 85, ::set_fov );
			self add_pick( "90", "fov", 90, ::set_fov );
			self add_pick( "95", "fov", 95, ::set_fov );
			self add_pick( "100", "fov", 100, ::set_fov );
			self add_pick( "105", "fov", 105, ::set_fov );
			self add_pick( "110", "fov", 110, ::set_fov );
			self add_pick( "115", "fov", 115, ::set_fov );
			self add_pick( "120 (PC Max)", "fov", 120, ::set_fov );
			self add_page( "Gun Size", "gunfov" );
			self add_tog( "Backup Method", "fovalt", ::toggle_fovalt );
			break;

		case "gunfov":
			self add_pick( "Normal", "gunfov", 0, ::set_gunfov );
			self add_pick( "Close", "gunfov", 65, ::set_gunfov );
			self add_pick( "Medium", "gunfov", 80, ::set_gunfov );
			self add_pick( "Far", "gunfov", 95, ::set_gunfov );
			self add_pick( "Farthest", "gunfov", 110, ::set_gunfov );
			break;

		case "weapons":
			self add_act( "Pack-a-Punch This Gun", ::pack_gun );
			self add_page( "Wonder Weapons", "guns", "wonder" );
			self add_page( "Assault Rifles", "guns", "ar" );
			self add_page( "Submachine Guns", "guns", "smg" );
			self add_page( "Shotguns", "guns", "shotgun" );
			self add_page( "Light Machine Guns", "guns", "lmg" );
			self add_page( "Snipers", "guns", "sniper" );
			self add_page( "Pistols", "guns", "pistol" );
			self add_page( "Launchers", "guns", "launcher" );
			self add_page( "Special Weapons", "specials" );
			self add_page( "Grenades", "throws" );
			self add_page( "Shields and Knife", "gear" );
			self add_page( "Ammo Types", "aat" );
			self add_act( "Undo Pack-a-Punch", ::unpack_gun );
			self add_act( "Refill Ammo", ::refill_ammo );
			self add_tog( "Carry 6 Guns", "carry", ::toggle_carry );
			self add_act( "Drop This Gun", ::drop_gun );
			break;

		case "guns":
			self add_guns( arg );
			break;

		case "gun":
			self add_act( "Regular", ::give_gun, arg, false );
			if( isdefined( packed_version( arg ) ) )
				self add_act( "Pack-a-Punched", ::give_gun, arg, true );
			break;

		case "specials":
			if( isdefined( self.characterindex ) )
			{
				self add_special( "Apothicon Sword", "glaive_apothicon_" + self.characterindex );
				self add_special( "Keeper Sword", "glaive_keeper_" + self.characterindex );
			}
			self add_from_list( level.nx_specials );
			break;

		case "throws":
			self add_from_list( level.nx_throws );
			break;

		case "gear":
			self add_from_list( level.nx_gear );
			break;

		case "aat":
			if( isdefined( level.aat ) )
			{
				keys = GetArrayKeys( level.aat );
				for( i = 0; i < keys.size; i++ )
				{
					if( keys[ i ] == "none" )
						continue;
					item = self add_item( nice_name( keys[ i ] ), "aat" );
					item.a = keys[ i ];
					item.fn = ::set_aat;
				}
			}
			self add_act( "Remove Ammo Type", ::set_aat, "none" );
			break;

		case "camos":
			self add_pick( "Dark Matter", "camo", 17, ::set_camo );
			self add_pick( "Diamond", "camo", 16, ::set_camo );
			self add_pick( "Gold", "camo", 15, ::set_camo );
			self add_tog( "Wear on Every Gun", "camoall", ::toggle_camoall );
			self add_page( "Multiplayer", "camolist", "mp" );
			self add_page( "Black Market", "camolist", "market" );
			self add_page( "Extras", "camolist", "extra" );
			self add_page( "Zombies", "camolist", "zm" );
			self add_page( "Pack-a-Punch", "camolist", "pap" );
			self add_page( "Campaign", "camolist", "cp" );
			self add_pick( "No Camo", "camo", 0, ::set_camo );
			break;

		case "camolist":
			for( i = 0; i < level.nx_camos.size; i++ )
			{
				if( level.nx_camos[ i ].group == arg )
					self add_pick( level.nx_camos[ i ].label, "camo", level.nx_camos[ i ].number, ::set_camo );
			}
			break;

		case "perks":
			self add_act( "All Perks", ::all_perks, self );
			keys = GetArrayKeys( level._custom_perks );
			for( i = 0; i < keys.size; i++ )
			{
				item = self add_item( nice_name( keys[ i ] ), "perk" );
				item.a = keys[ i ];
				item.fn = ::toggle_perk;
			}
			self add_tog( "Keep Perks When Down", "keep", ::toggle_keep );
			self add_tog( "No Perk Limit", "nolimit", ::toggle_nolimit );
			self add_act( "Remove All Perks", ::remove_perks );
			break;

		case "powerups":
			for( i = 0; i < level.nx_drops.size; i++ )
			{
				if( isdefined( level.zombie_powerups[ level.nx_drops[ i ].name ] ) )
					self add_act( level.nx_drops[ i ].label, ::drop_powerup, level.nx_drops[ i ].name );
			}
			self add_act( "Make It Rain", ::rain_powerups );
			self add_tog( "Shots Drop Power-Ups", "dropgun", ::toggle_dropgun );
			break;

		case "gums":
			for( i = 0; i < level.nx_gums.size; i++ )
			{
				if( isdefined( level.bgb ) && isdefined( level.bgb[ level.nx_gums[ i ].name ] ) )
					self add_act( level.nx_gums[ i ].label, ::give_gum, level.nx_gums[ i ].name );
			}
			break;

		case "points":
			self add_act( "Give 1,000", ::give_points, 1000 );
			self add_act( "Give 5,000", ::give_points, 5000 );
			self add_act( "Give 10,000", ::give_points, 10000 );
			self add_act( "Give 50,000", ::give_points, 50000 );
			self add_act( "Give 100,000", ::give_points, 100000 );
			self add_act( "Give 1,000,000", ::give_points, 1000000 );
			self add_tog( "Infinite Points", "rich", ::toggle_rich );
			self add_act( "Back to 500", ::set_points, 500 );
			self add_act( "Take It All", ::set_points, 0 );
			break;

		case "rounds":
			self add_act( "Next Round", ::skip_rounds, 1 );
			self add_act( "Skip 5 Rounds", ::skip_rounds, 5 );
			self add_act( "Skip 10 Rounds", ::skip_rounds, 10 );
			self add_page( "Go to Round", "goto" );
			self add_act( "Finish This Round", ::finish_round );
			self add_act( "Go Back a Round", ::skip_rounds, -1 );
			break;

		case "goto":
			self add_act( "Round 1", ::goto_round, 1 );
			self add_act( "Round 5", ::goto_round, 5 );
			self add_act( "Round 10", ::goto_round, 10 );
			self add_act( "Round 15", ::goto_round, 15 );
			self add_act( "Round 20", ::goto_round, 20 );
			self add_act( "Round 25", ::goto_round, 25 );
			self add_act( "Round 30", ::goto_round, 30 );
			self add_act( "Round 40", ::goto_round, 40 );
			self add_act( "Round 50", ::goto_round, 50 );
			self add_act( "Round 75", ::goto_round, 75 );
			self add_act( "Round 100", ::goto_round, 100 );
			self add_act( "Round 150", ::goto_round, 150 );
			self add_act( "Round 200", ::goto_round, 200 );
			self add_act( "Round 255 (Max)", ::goto_round, 255 );
			break;

		case "zombies":
			self add_act( "Kill Them All", ::kill_zombies );
			self add_tog( "Freeze Zombies", "freeze", ::toggle_freeze );
			self add_tog( "One-Hit Kills", "onehit", ::toggle_onehit );
			self add_tog( "Stop Spawning", "nospawn", ::toggle_nospawn );
			self add_page( "Zombie Speed", "zspeed" );
			self add_act( "Bring to My Aim", ::bring_zombies );
			self add_act( "Launch Them", ::launch_zombies );
			self add_act( "Leave One Zombie", ::leave_one );
			self add_act( "Turn Into Crawlers", ::make_crawlers );
			self add_act( "Set Them on Fire", ::burn_zombies );
			self add_act( "Pop Their Heads", ::pop_heads );
			self add_page( "Zombies at Once", "zlimit" );
			break;

		case "zlimit":
			self add_pick( "8", "zlimit", 8, ::set_zlimit );
			self add_pick( "16", "zlimit", 16, ::set_zlimit );
			self add_pick( "24 (Normal)", "zlimit", 24, ::set_zlimit );
			self add_pick( "32", "zlimit", 32, ::set_zlimit );
			self add_pick( "40", "zlimit", 40, ::set_zlimit );
			break;

		case "zspeed":
			self add_pick( "Normal", "zspeed", "normal", ::set_zspeed );
			self add_pick( "Walk", "zspeed", "walk", ::set_zspeed );
			self add_pick( "Run", "zspeed", "run", ::set_zspeed );
			self add_pick( "Sprint", "zspeed", "sprint", ::set_zspeed );
			break;

		case "map":
			self add_act( "Turn On Power", ::power_on );
			self add_act( "Open All Doors", ::open_doors );
			self add_tog( "Box Costs 10", "cheapbox", ::toggle_cheapbox );
			self add_tog( "Box Never Moves", "stillbox", ::toggle_stillbox );
			self add_act( "Tear Down Barricades", ::open_windows );
			self add_act( "End the Game", ::end_game );
			break;

		case "teleport":
			self add_act( "Where I'm Aiming", ::go_to_aim );
			self add_act( "Save This Spot", ::save_spot );
			self add_act( "Go to Saved Spot", ::load_spot );
			self add_act( "Mystery Box", ::go_to_box );
			self add_act( "Pack-a-Punch Machine", ::go_to_pack );
			self add_page( "Perk Machines", "machines" );
			break;

		case "machines":
			used = [];
			machines = GetEntArray( "zombie_vending", "targetname" );
			for( i = 0; i < machines.size; i++ )
			{
				perk = machines[ i ].script_noteworthy;
				if( !isdefined( perk ) || isdefined( used[ perk ] ) )
					continue;
				used[ perk ] = true;
				self add_act( nice_name( perk ), ::go_near, machines[ i ].origin );
			}
			break;

		case "fun":
			self add_tog( "Explosive Rounds", "boom", ::toggle_boom );
			self add_page( "My Shots Fire", "shots" );
			self add_tog( "Auto-Aim (Hold L2)", "aim", ::toggle_aim );
			self add_tog( "Teleport Gun", "warpgun", ::toggle_warpgun );
			self add_tog( "Force Field", "field", ::toggle_field );
			self add_page( "Game Speed", "gspeed" );
			break;

		case "gspeed":
			self add_pick( "Normal", "gspeed", 1, ::set_gspeed );
			self add_pick( "Fast", "gspeed", 1.5, ::set_gspeed );
			self add_pick( "Very Fast", "gspeed", 2, ::set_gspeed );
			self add_pick( "Slow", "gspeed", 0.6, ::set_gspeed );
			self add_pick( "Very Slow", "gspeed", 0.3, ::set_gspeed );
			break;

		case "shots":
			self add_pick( "Normal Bullets", "bullets", "normal", ::set_bullets );
			for( i = 0; i < level.nx_shots.size; i++ )
			{
				weapon = GetWeapon( level.nx_shots[ i ] );
				if( weapon != level.weaponnone )
					self add_pick( weapon_label( weapon ), "bullets", level.nx_shots[ i ], ::set_bullets );
			}
			break;

		case "everyone":
			self add_act( "Give All 10,000", ::everyone, "points" );
			self add_act( "All Perks for All", ::everyone, "perks" );
			self add_act( "Revive Everyone", ::everyone, "revive" );
			self add_act( "Bring Everyone Here", ::everyone, "bring" );
			self add_act( "Max Ammo for All", ::everyone, "ammo" );
			self add_tog( "God Mode for All", "allgod", ::toggle_allgod );
			self add_tog( "Infinite Ammo for All", "allammo", ::toggle_allammo );
			break;

		case "look":
			self add_pick( "Match the Map", "look", -1, ::set_look );
			for( i = 0; i < level.nx_looks.size; i++ )
				self add_pick( level.nx_looks[ i ].label, "look", i, ::set_look );
			self add_tog( "RGB", "rgb", ::toggle_rgb );
			self add_page( "Where It Opens", "place" );
			break;

		case "place":
			self add_pick( "Middle", "place", "middle", ::set_place );
			self add_pick( "Left Side", "place", "left", ::set_place );
			self add_pick( "Right Side", "place", "right", ::set_place );
			break;
	}

	if( self.nx_items.size == 0 )
		self add_item( "Not on this map", "note" );
}

// Every gun of one kind that the map you are on has
add_guns( group )
{
	used = [];

	if( group == "wonder" )
	{
		for( i = 0; i < level.nx_wonders.size; i++ )
		{
			weapon = GetWeapon( level.nx_wonders[ i ] );
			if( weapon == level.weaponnone )
				continue;
			label = weapon_label( weapon );
			if( isdefined( used[ label ] ) )
				continue;
			used[ label ] = true;
			self add_page( label, "gun", weapon );
		}
	}

	keys = GetArrayKeys( level.zombie_weapons );
	for( i = 0; i < keys.size; i++ )
	{
		if( gun_group( keys[ i ] ) != group )
			continue;
		label = weapon_label( keys[ i ] );
		if( isdefined( used[ label ] ) )
			continue;
		used[ label ] = true;
		self add_page( label, "gun", keys[ i ] );
	}
}

gun_group( weapon )
{
	if( zm_utility::is_hero_weapon( weapon ) || zm_utility::is_offhand_weapon( weapon ) || zm_utility::is_melee_weapon( weapon ) )
		return "none";

	if( zm_weapons::is_wonder_weapon( weapon ) )
		return "wonder";

	name = weapon.name;
	if( IsSubStr( name, "sniper_" ) )
		return "sniper";
	if( IsSubStr( name, "launcher_" ) )
		return "launcher";
	if( IsSubStr( name, "pistol_" ) )
		return "pistol";
	if( IsSubStr( name, "shotgun_" ) )
		return "shotgun";
	if( IsSubStr( name, "smg_" ) )
		return "smg";
	if( IsSubStr( name, "lmg_" ) )
		return "lmg";

	switch( weapon.weapclass )
	{
		case "rifle":
			return "ar";
		case "smg":
			return "smg";
		case "mg":
			return "lmg";
		case "spread":
			return "shotgun";
		case "pistol":
			return "pistol";
		case "rocketlauncher":
			return "launcher";
	}

	return "launcher";
}

add_from_list( names )
{
	used = [];

	for( i = 0; i < names.size; i++ )
	{
		label = nice_name( names[ i ] );
		if( isdefined( used[ label ] ) )
			continue;
		if( self add_special( label, names[ i ] ) )
			used[ label ] = true;
	}
}

add_special( label, name )
{
	weapon = GetWeapon( name );
	if( weapon == level.weaponnone )
		return false;

	self add_act( label, ::give_special, weapon );
	return true;
}

nice_name( name )
{
	if( isdefined( level.nx_names[ name ] ) )
		return level.nx_names[ name ];
	return name;
}

weapon_label( weapon )
{
	if( isdefined( level.nx_names[ weapon.name ] ) )
		return level.nx_names[ weapon.name ];
	if( isdefined( weapon.displayname ) && weapon.displayname != "" )
		return MakeLocalizedString( weapon.displayname );
	return weapon.name;
}

packed_version( weapon )
{
	if( isdefined( level.zombie_weapons[ weapon ] ) && isdefined( level.zombie_weapons[ weapon ].upgrade ) )
		return level.zombie_weapons[ weapon ].upgrade;

	name = weapon.name + "_upgraded";
	if( isdefined( level.nx_packed[ weapon.name ] ) )
		name = level.nx_packed[ weapon.name ];

	packed = GetWeapon( name );
	if( packed == level.weaponnone )
		return undefined;
	return packed;
}

// ---------------------------------------------------------------------------
// 5. WHAT YOU SEE
// ---------------------------------------------------------------------------

// A tall panel with the name on top, the page under it, and fifteen rows. Two lines of light
// come in from the frame and point at the row you are on. The pieces are made when the menu
// opens and given back when it closes, so the game has room for its own. In between they are
// only moved, recolored or given other text, because making and removing them all the time is
// hard on the game.
build_hud()
{
	mid = level.nx_wide / 2;
	half = level.nx_tall / 2;
	wide = level.nx_wide;
	tall = level.nx_tall;
	white = ( 1, 1, 1 );
	look = self my_look();

	self.nx_look = look;
	self.nx_pieces = [];
	self.nx_hud = [];
	self.nx_rows = [];
	self.nx_letters = [];
	self.nx_edges = [];
	self.nx_glow = [];
	self.nx_lines = [];
	self.nx_sparks = [];

	self.nx_hud[ "panel" ] = self new_box( mid, 0, wide, tall, ( 0.02, 0.02, 0.03 ), 0.92, 1 );
	self.nx_hud[ "title" ] = self new_text( mid, 76 - half, "default", 1.4, white, 1, 7 );
	self.nx_hud[ "foot" ] = self new_text( mid, half - 21, "default", 1, white, 0.6, 7 );

	for( i = 0; i < level.nx_shown; i++ )
	{
		row = self new_text( mid, row_y( i ), "default", 1.25, white, 0, 7 );
		self.nx_rows[ i ] = row;
	}

	for( i = 0; i < level.nx_name.size; i++ )
	{
		letter = self new_text( mid + ( i - 2.5 ) * 26, 43 - half, "objective", 3.6, look.accent, 1, 7 );
		letter SetText( level.nx_name[ i ] );
		self.nx_letters[ i ] = letter;
	}

	// on both sides: the whole line, the brighter part near the word, its bright end, and a glow
	for( side = 0; side < 2; side++ )
	{
		self new_line( side, 1, 0.26, 4 );
		self new_line( side, 1, 0.4, 4 );
		self new_line( side, 1, 1, 5 );
		self new_line( side, 3, 0.14, 3 );
		self.nx_sparks[ side ] = self new_box( mid, 0, 14, 1, white, 0, 5 );
	}
	self.nx_hud[ "rule" ] = self new_box( mid, 90 - half, 120, 1, look.accent, 0.5, 4 );
	self.nx_hud[ "mark" ] = self new_box( wide - 4, 0, 2, 30, look.accent, 0, 4 );

	// the frame: two halves on every side, clockwise from the top left
	self.nx_edges[ 0 ] = self new_box( wide * 0.25, 0 - half, mid, 1, look.accent, 1, 6 );
	self.nx_edges[ 1 ] = self new_box( wide * 0.75, 0 - half, mid, 1, look.accent, 1, 6 );
	self.nx_edges[ 2 ] = self new_box( wide, 0 - half / 2, 1, half, look.accent, 1, 6 );
	self.nx_edges[ 3 ] = self new_box( wide, half / 2, 1, half, look.accent, 1, 6 );
	self.nx_edges[ 4 ] = self new_box( wide * 0.75, half, mid, 1, look.accent, 1, 6 );
	self.nx_edges[ 5 ] = self new_box( wide * 0.25, half, mid, 1, look.accent, 1, 6 );
	self.nx_edges[ 6 ] = self new_box( 0, half / 2, 1, half, look.accent, 1, 6 );
	self.nx_edges[ 7 ] = self new_box( 0, 0 - half / 2, 1, half, look.accent, 1, 6 );

	// and the glow around it
	self.nx_glow[ 0 ] = self new_box( mid, 0 - half - 1.5, wide + 5, 2, look.accent, 0.3, 2 );
	self.nx_glow[ 1 ] = self new_box( wide + 1.5, 0, 2, tall, look.accent, 0.3, 2 );
	self.nx_glow[ 2 ] = self new_box( mid, half + 1.5, wide + 5, 2, look.accent, 0.3, 2 );
	self.nx_glow[ 3 ] = self new_box( -1.5, 0, 2, tall, look.accent, 0.3, 2 );
}

// The game shows two lots of 31 pieces for each player, one with archived on and one with it
// off, and puts about 8 of its own in the second. So the 25 boxes go in the first lot and the
// 23 texts in the second, or some of them would never show up.
new_piece( x, y, color, alpha, sort )
{
	e = NewClientHudElem( self );
	e.alignx = "center";
	e.aligny = "middle";
	e.vertalign = "middle";
	e.horzalign = self place_align();
	e.x = self place_x( x );
	e.y = y;
	e.color = color;
	e.alpha = 0;
	e.sort = sort;
	e.foreground = true;
	e.hidewheninmenu = true;

	e.nx_from = x;
	e.nx_x = e.x;
	e.nx_y = y;
	e.nx_alpha = alpha;
	return e;
}

// side 0 is left and 1 is right. Their inner ends are what moves, so that is where x is.
new_line( side, tall, alpha, sort )
{
	e = self new_box( level.nx_wide / 2, 0, 10, tall, self.nx_look.accent, alpha, sort );
	e.alignx = "right";
	if( side == 1 )
		e.alignx = "left";
	self.nx_lines[ self.nx_lines.size ] = e;
}

new_box( x, y, wide, tall, color, alpha, sort )
{
	e = self new_piece( x, y, color, alpha, sort );
	e.archived = true;
	e SetShader( "white", Int( wide ), Int( tall ) );
	e.nx_wide = Int( wide );
	e.nx_tall = Int( tall );
	self.nx_pieces[ self.nx_pieces.size ] = e;
	return e;
}

// rows are left out of the pieces that open and close together, they come in one by one
new_text( x, y, font, scale, color, alpha, sort )
{
	e = self new_piece( x, y, color, alpha, sort );
	e.archived = false;
	e.font = font;
	e.fontscale = scale;
	e SetText( "" );
	if( alpha > 0 )
		self.nx_pieces[ self.nx_pieces.size ] = e;
	return e;
}

// The menu opens in the middle, or on the left or the right side if you pick that
place_align()
{
	if( self.nx_val[ "place" ] == "left" )
		return "user_left";
	if( self.nx_val[ "place" ] == "right" )
		return "user_right";
	return "center";
}

place_x( x )
{
	if( self.nx_val[ "place" ] == "left" )
		return x + 10;
	if( self.nx_val[ "place" ] == "right" )
		return x - level.nx_wide - 10;
	return x - level.nx_wide / 2;
}

row_y( slot )
{
	return level.nx_first + slot * level.nx_step;
}

open_menu()
{
	self.nx_open = true;
	self.nx_stack = [];
	self.nx_id = "main";
	self.nx_arg = undefined;
	self.nx_title = "Main Menu";
	self.nx_index = self.nx_main_index;
	self.nx_top = 0;
	self lock_controls();
	self build_page( "main" );
	self move_window();

	self build_hud();
	self.nx_hud[ "foot" ] SetText( level.nx_help );
	if( self is_on( "rgb" ) )
		self paint_rgb( 0 );
	self pop_in( 0.2 );
	self show_page( 0.5 );
	self thread run_rgb();
}

// it pops up: everything starts a little closer to the middle and a little smaller
pop_in( time )
{
	mid = self place_x( level.nx_wide / 2 );
	for( i = 0; i < self.nx_pieces.size; i++ )
	{
		e = self.nx_pieces[ i ];
		e.x = mid + ( e.nx_x - mid ) * 0.9;
		e.y = e.nx_y * 0.9;
		e.alpha = 0;
		e MoveOverTime( time );
		e.x = e.nx_x;
		e.y = e.nx_y;
		if( isdefined( e.nx_wide ) )
		{
			e SetShader( "white", smaller( e.nx_wide ), smaller( e.nx_tall ) );
			e ScaleOverTime( time, e.nx_wide, e.nx_tall );
		}
		e FadeOverTime( time * 0.8 );
		e.alpha = e.nx_alpha;
	}

	// the lines come in from the frame
	self aim_lines( row_y( self.nx_index - self.nx_top ), level.nx_wide / 2 - 2, 0.05 );
}

pop_out( time )
{
	mid = self place_x( level.nx_wide / 2 );
	for( i = 0; i < self.nx_pieces.size; i++ )
	{
		e = self.nx_pieces[ i ];
		e MoveOverTime( time );
		e.x = mid + ( e.x - mid ) * 0.95;
		e.y = e.y * 0.95;
		e fade_to( 0, time );
	}
}

smaller( size )
{
	size = Int( size * 0.9 );
	if( size < 1 )
		return 1;
	return size;
}

close_menu()
{
	self.nx_open = false;
	self notify( "nx_close" );
	self notify( "nx_say" );

	if( self.nx_stack.size == 0 )
		self.nx_main_index = self.nx_index;
	else
		self.nx_main_index = self.nx_stack[ 0 ].index;

	self notify( "nx_moved" );
	self pop_out( 0.15 );
	self fade_rows( 0, 0.15 );
	self thread unlock_when_released();
	wait 0.2;

	for( i = 0; i < self.nx_pieces.size; i++ )
		self.nx_pieces[ i ] Destroy();
	for( i = 0; i < self.nx_rows.size; i++ )
		self.nx_rows[ i ] Destroy();
	self.nx_pieces = [];
	self.nx_rows = [];
}

press_select()
{
	item = self.nx_items[ self.nx_index ];
	if( item.kind == "note" )
		return;

	if( item.kind == "page" )
	{
		self enter_page( item );
		return;
	}

	self flash_select();

	if( isdefined( item.b ) )
		self thread [[ item.fn ]]( item.a, item.b );
	else if( isdefined( item.a ) )
		self thread [[ item.fn ]]( item.a );
	else
		self thread [[ item.fn ]]();

	// moving the menu to another place draws the page again by itself
	if( isdefined( item.key ) && item.key == "place" )
		return;

	self repaint();
	self thread repaint_soon();
}

enter_page( item )
{
	spot = SpawnStruct();
	spot.id = self.nx_id;
	spot.arg = self.nx_arg;
	spot.title = self.nx_title;
	spot.index = self.nx_index;
	spot.top = self.nx_top;
	self.nx_stack[ self.nx_stack.size ] = spot;

	slot = self.nx_index - self.nx_top;
	title = self.nx_hud[ "title" ];
	title SetText( item.label );
	title.y = row_y( slot );
	title.fontscale = 1.5;
	title.alpha = 1;
	title MoveOverTime( 0.2 );
	title.y = title.nx_y;
	title ChangeFontScaleOverTime( 0.2 );
	title.fontscale = 1.4;
	self.nx_rows[ slot ].alpha = 0;
	self fade_rows( -0.4, 0.1 );
	self notify( "nx_moved" );
	self aim_lines( row_y( slot ), 0, 0.1 );
	wait 0.1;

	self.nx_id = item.id;
	self.nx_arg = item.a;
	self.nx_title = item.label;
	self.nx_index = 0;
	self.nx_top = 0;
	self build_page( item.id, item.a );
	self start_on_current();
	self move_window();
	self show_page( 0.5 );
}

go_back()
{
	last = self.nx_stack.size - 1;
	if( last < 0 )
	{
		self close_menu();
		return;
	}

	spot = self.nx_stack[ last ];
	stack = [];
	for( i = 0; i < last; i++ )
		stack[ i ] = self.nx_stack[ i ];
	self.nx_stack = stack;

	self.nx_hud[ "title" ] fade_to( 0, 0.1 );
	self fade_rows( 0.4, 0.1 );
	self notify( "nx_moved" );
	self aim_lines( row_y( self.nx_index - self.nx_top ), 0, 0.1 );
	wait 0.1;

	self.nx_id = spot.id;
	self.nx_arg = spot.arg;
	self.nx_title = spot.title;
	self.nx_index = spot.index;
	self.nx_top = spot.top;
	self build_page( spot.id, spot.arg );
	self move_window();
	self.nx_hud[ "title" ] SetText( self.nx_title );
	self.nx_hud[ "title" ] fade_to( 1, 0.25 );
	self show_page( -0.5 );

	// and on the way back the title drops down and is that word again
	slot = self.nx_index - self.nx_top;
	row = self.nx_rows[ slot ];
	row.y = self.nx_hud[ "title" ].nx_y;
	row.fontscale = 1.4;
	row.alpha = 1;
	self glide_row( slot, 0.2 );
}

// Pages like Field of View open on the choice you already have. Camos always
// open at the top, on Dark Matter.
start_on_current()
{
	if( self.nx_id == "camos" )
		return;

	for( i = 0; i < self.nx_items.size; i++ )
	{
		if( self.nx_items[ i ].kind == "pick" && self item_on( self.nx_items[ i ] ) )
		{
			self.nx_index = i;
			return;
		}
	}
}

// Which part of a long list is on screen. The row you are on keeps two rows of
// room above and below it.
move_window()
{
	extra = self.nx_items.size - level.nx_shown;
	if( self.nx_index >= self.nx_items.size )
		self.nx_index = self.nx_items.size - 1;

	if( extra <= 0 )
	{
		self.nx_top = 0;
		return;
	}

	if( self.nx_index < self.nx_top + 2 )
		self.nx_top = self.nx_index - 2;
	if( self.nx_index > self.nx_top + level.nx_shown - 3 )
		self.nx_top = self.nx_index - level.nx_shown + 3;

	if( self.nx_top > extra )
		self.nx_top = extra;
	if( self.nx_top < 0 )
		self.nx_top = 0;
}

roll( dir )
{
	count = self.nx_items.size;
	if( count < 2 )
		return;

	was = self.nx_index - self.nx_top;
	top = self.nx_top;
	target = self.nx_index + dir;
	self.nx_index = ( target + count ) % count;
	self move_window();

	now = self.nx_index - self.nx_top;
	if( self.nx_top != top && self.nx_index == target )
		self pass_rows( dir );
	for( i = 0; i < level.nx_shown; i++ )
	{
		if( self.nx_top == top )
		{
			// only the rows that change: around the one you left and around the one you are on
			if( Abs( i - was ) < 2 || Abs( i - now ) < 2 )
				self glide_row( i, 0.12 );
		}
		else
		{
			// from one end of a long list straight to the other
			if( self.nx_index != target )
				self place_row( i, dir * 2 );
			self glide_row( i, 0.12 );
		}
	}

	self paint_focus( 0.1 );
}

// the row that leaves at one end comes back in at the other
pass_rows( dir )
{
	count = level.nx_shown;
	rows = [];
	for( i = 0; i < count; i++ )
		rows[ i ] = self.nx_rows[ ( i + dir + count ) % count ];
	self.nx_rows = rows;

	fresh = 0;
	if( dir > 0 )
		fresh = count - 1;
	self place_row( fresh, dir );
}

// puts a row somewhere right away, unseen, so it can glide in from there
place_row( slot, shift_rows )
{
	row = self.nx_rows[ slot ];
	row.x = row.nx_x;
	row.y = row_y( slot + shift_rows );
	row.alpha = 0;
	row.fontscale = 1.25;
}

glide_row( slot, time )
{
	row = self.nx_rows[ slot ];
	index = self.nx_top + slot;
	item = self.nx_items[ index ];
	away = Abs( index - self.nx_index );

	alpha = 0;
	scale = 1.25;
	color = ( 0.94, 0.92, 0.9 );

	if( isdefined( item ) )
	{
		row SetText( self row_text( item, away == 0 ) );

		alpha = 0.55;
		if( away == 1 )
		{
			alpha = 0.78;
			scale = 1.32;
		}
		if( self item_on( item ) )
		{
			alpha = 0.95;
			color = self.nx_look.accent;
		}
		if( away == 0 )
		{
			alpha = 1;
			scale = 1.5;
			color = ( 1, 1, 1 );
		}

		// a long list fades where it goes on
		if( slot == 0 && self.nx_top > 0 )
			alpha = 0.25;
		if( slot == level.nx_shown - 1 && index < self.nx_items.size - 1 )
			alpha = 0.25;
	}
	else
		row SetText( "" );

	row MoveOverTime( time );
	row.x = row.nx_x;
	row.y = row_y( slot );
	row ChangeFontScaleOverTime( time );
	row.fontscale = scale;
	row FadeOverTime( time );
	row.color = color;
	row.alpha = alpha;
}

// Switches that are on say so, and the whole row takes the color of the look. The ones that
// are off only say it on the row you are on, to keep the page calm.
row_text( item, picked )
{
	if( item.kind != "tog" && item.kind != "perk" )
		return item.label;
	if( self item_on( item ) )
		return item.label + "   On";
	if( picked )
		return item.label + "   Off";
	return item.label;
}

fade_rows( shift_rows, time )
{
	for( i = 0; i < level.nx_shown; i++ )
	{
		row = self.nx_rows[ i ];
		row MoveOverTime( time );
		row.y = row_y( i + shift_rows );
		row FadeOverTime( time );
		row.alpha = 0;
	}
}

// The rows rise in, or sink in on the way back, first the one you are on and then the ones
// around it.
show_page( shift_rows )
{
	if( self.nx_stack.size == 0 && shift_rows > 0 )
		self.nx_hud[ "title" ] SetText( self.nx_title );

	slot = self.nx_index - self.nx_top;
	for( i = 0; i < level.nx_shown; i++ )
	{
		self place_row( i, shift_rows );
		self glide_row( i, 0.12 + Abs( i - slot ) * 0.012 );
	}

	self paint_focus( 0.15 );
}

// The lines go to the row you are on. They arrive a little wide and then close in on the word.
paint_focus( time )
{
	slot = self.nx_index - self.nx_top;
	self thread close_in( slot, time );

	// in a long list, a mark on the right shows how far down you are
	mark = self.nx_hud[ "mark" ];
	mark.nx_alpha = 0;
	if( self.nx_items.size > level.nx_shown )
	{
		mark.nx_alpha = 0.9;
		mark MoveOverTime( time );
		mark.y = level.nx_first + ( level.nx_shown - 1 ) * level.nx_step * self.nx_index / ( self.nx_items.size - 1 );
		mark.nx_y = mark.y;
	}
	mark FadeOverTime( time );
	mark.alpha = mark.nx_alpha;
}

close_in( slot, time )
{
	self notify( "nx_moved" );
	self endon( "nx_moved" );
	self endon( "nx_close" );
	self endon( "disconnect" );

	item = self.nx_items[ self.nx_index ];
	gap = words_wide( self row_text( item, true ) ) / 2 + 13;
	self aim_lines( row_y( slot ), gap + 8, time );
	wait time;
	self aim_lines( row_y( slot ), gap, 0.15 );
}

// Moves both lines to a height and opens them this far from the middle
aim_lines( y, gap, time )
{
	mid = self place_x( level.nx_wide / 2 );
	room = level.nx_wide / 2 - 1;
	if( gap > room - 6 && gap < room )
		gap = room - 6;
	long = room - gap;
	share = StrTok( "1 0.6 0.28 0.6", " " );

	for( i = 0; i < self.nx_lines.size; i++ )
	{
		e = self.nx_lines[ i ];
		wide = Int( long * Float( share[ i % 4 ] ) );
		if( wide < 1 )
			wide = 1;
		e MoveOverTime( time );
		e.x = mid - gap;
		if( i >= 4 )
			e.x = mid + gap;
		e.y = y;
		e ScaleOverTime( time, wide, e.nx_tall );
	}
	self.nx_gap = gap;
}

// About how wide a text is on the row you are on. The game can't measure text for a script,
// so this goes by three kinds of letters.
words_wide( text )
{
	wide = 0;
	for( i = 0; i < text.size; i++ )
	{
		letter = GetSubStr( text, i, i + 1 );
		if( IsSubStr( "iljtfrI1 .,'()-", letter ) )
			wide += 0.32;
		else if( IsSubStr( "mwMW", letter ) )
			wide += 0.84;
		else
			wide += 0.57;
	}
	return wide * 14.4;
}

item_on( item )
{
	switch( item.kind )
	{
		case "tog":
			return self is_on( item.key );
		case "pick":
			return self.nx_val[ item.key ] == item.a;
		case "perk":
			return self HasPerk( item.a );
		case "aat":
			weapon = zm_weapons::get_nonalternate_weapon( self GetCurrentWeapon() );
			return isdefined( self.aat ) && isdefined( self.aat[ weapon ] ) && self.aat[ weapon ] == item.a;
	}

	return false;
}

// Square: the word jumps, and the light runs from it back out to the frame
flash_select()
{
	for( i = 0; i < self.nx_lines.size; i++ )
	{
		e = self.nx_lines[ i ];
		e.color = ( 1, 1, 1 );
		e tint( self line_color( i ), 0.3 );
	}

	mid = self place_x( level.nx_wide / 2 );
	y = row_y( self.nx_index - self.nx_top );
	for( i = 0; i < self.nx_sparks.size; i++ )
	{
		way = i * 2 - 1;
		e = self.nx_sparks[ i ];
		e.x = mid + way * self.nx_gap;
		e.y = y;
		e.alpha = 1;
		e MoveOverTime( 0.25 );
		e.x = mid + way * ( level.nx_wide / 2 - 8 );
		e fade_to( 0, 0.25 );
	}

	row = self.nx_rows[ self.nx_index - self.nx_top ];
	row.fontscale = 1.7;
	row ChangeFontScaleOverTime( 0.2 );
	row.fontscale = 1.5;
}

// the left line and the right line each have a color of their own out of the rainbow
line_color( i )
{
	if( !self is_on( "rgb" ) )
		return self.nx_look.accent;
	if( i < 4 )
		return level.nx_rgb[ ( self.nx_hue + 3 ) % 24 ];
	return level.nx_rgb[ ( self.nx_hue + 9 ) % 24 ];
}

repaint()
{
	for( i = 0; i < level.nx_shown; i++ )
	{
		if( i != self.nx_index - self.nx_top )
			self glide_row( i, 0.15 );
	}
	self paint_picked();
}

// the row you are on, without making it jump
paint_picked()
{
	item = self.nx_items[ self.nx_index ];
	row = self.nx_rows[ self.nx_index - self.nx_top ];
	row SetText( self row_text( item, true ) );
	row FadeOverTime( 0.15 );
	row.color = ( 1, 1, 1 );
	row.alpha = 1;
}

// some things, like perks, take a moment to change
repaint_soon()
{
	self endon( "disconnect" );
	wait 0.15;

	if( self.nx_open )
		self repaint();
}

// The rainbow. It runs through the name from left to right and around the frame.
run_rgb()
{
	self endon( "disconnect" );
	self endon( "nx_close" );

	while( true )
	{
		wait 0.25;
		if( self is_on( "rgb" ) )
		{
			self.nx_hue = ( self.nx_hue + 23 ) % 24;
			self paint_rgb( 0.3 );
		}
	}
}

paint_rgb( time )
{
	for( i = 0; i < self.nx_letters.size; i++ )
		self.nx_letters[ i ] tint( level.nx_rgb[ ( self.nx_hue + i ) % 24 ], time );
	for( i = 0; i < self.nx_edges.size; i++ )
		self.nx_edges[ i ] tint( level.nx_rgb[ ( self.nx_hue + i * 3 ) % 24 ], time );
	for( i = 0; i < self.nx_glow.size; i++ )
		self.nx_glow[ i ] tint( level.nx_rgb[ ( self.nx_hue + i * 6 + 1 ) % 24 ], time );
	for( i = 0; i < self.nx_lines.size; i++ )
		self.nx_lines[ i ] tint( self line_color( i ), time );
}

// called on a piece, 0 seconds is right away
tint( color, time )
{
	if( time > 0 )
		self FadeOverTime( time );
	self.color = color;
}

// puts the colors of the look on everything that isn't a row
paint_look( time )
{
	look = self my_look();
	self.nx_look = look;

	self.nx_hud[ "rule" ] tint( look.accent, time );
	self.nx_hud[ "mark" ] tint( look.accent, time );

	if( self is_on( "rgb" ) )
		return;

	for( i = 0; i < self.nx_letters.size; i++ )
		self.nx_letters[ i ] tint( look.accent, time );
	for( i = 0; i < self.nx_edges.size; i++ )
		self.nx_edges[ i ] tint( look.accent, time );
	for( i = 0; i < self.nx_glow.size; i++ )
		self.nx_glow[ i ] tint( look.accent, time );
	for( i = 0; i < self.nx_lines.size; i++ )
		self.nx_lines[ i ] tint( look.accent, time );
}

// the look you picked, or the one that goes with the map
my_look()
{
	pick = self.nx_val[ "look" ];
	if( pick < 0 )
		pick = map_look();
	return level.nx_looks[ pick ];
}

// a short message along the bottom of the menu
tell( text )
{
	self notify( "nx_say" );
	self endon( "nx_say" );
	self endon( "disconnect" );

	if( !self.nx_open )
		return;

	foot = self.nx_hud[ "foot" ];
	foot SetText( text );
	foot.alpha = 0;
	foot FadeOverTime( 0.1 );
	foot.color = self.nx_look.accent;
	foot.alpha = 1;
	wait 1.8;

	foot FadeOverTime( 0.2 );
	foot.alpha = 0;
	wait 0.2;

	foot SetText( level.nx_help );
	foot FadeOverTime( 0.2 );
	foot.color = ( 1, 1, 1 );
	foot.alpha = foot.nx_alpha;
}

// ---------------------------------------------------------------------------
// 6. WHAT EACH OPTION DOES
// ---------------------------------------------------------------------------

is_on( key )
{
	return isdefined( self.nx_on[ key ] ) && self.nx_on[ key ];
}

// a game setting as a number, or the other number when the game has no such setting
dvar_number( name, other )
{
	text = GetDvarString( name );
	if( !isdefined( text ) || text == "" )
		return other;
	return Float( text );
}

// flips a switch, says if it is now on, and stops the old loop when it goes off
flip( key )
{
	self.nx_on[ key ] = !self is_on( key );
	if( !self.nx_on[ key ] )
		self notify( "nx_off_" + key );
	return self.nx_on[ key ];
}

// --- player

toggle_god()
{
	self endon( "disconnect" );
	self endon( "nx_off_god" );

	if( !self flip( "god" ) )
		return;

	self thread god_off();
	while( true )
	{
		self EnableInvulnerability();
		wait 0.25;
	}
}

god_off()
{
	self endon( "disconnect" );
	self waittill( "nx_off_god" );
	self DisableInvulnerability();
}

toggle_ammo()
{
	self endon( "disconnect" );
	self endon( "nx_off_ammo" );

	if( !self flip( "ammo" ) )
		return;

	while( true )
	{
		self fill_gun( self GetCurrentWeapon() );
		self top_up( self zm_utility::get_player_lethal_grenade() );
		self top_up( self zm_utility::get_player_tactical_grenade() );
		wait 0.1;
	}
}

fill_gun( weapon )
{
	if( !isdefined( weapon ) || weapon == level.weaponnone || zm_utility::is_hero_weapon( weapon ) )
		return;

	self GiveMaxAmmo( weapon );
	self SetWeaponAmmoClip( weapon, weapon.clipsize );

	if( isdefined( weapon.dualwieldweapon ) && weapon.dualwieldweapon != level.weaponnone )
		self SetWeaponAmmoClip( weapon.dualwieldweapon, weapon.dualwieldweapon.clipsize );
}

top_up( weapon )
{
	if( isdefined( weapon ) && weapon != level.weaponnone && self HasWeapon( weapon ) )
		self GiveMaxAmmo( weapon );
}

toggle_special()
{
	self endon( "disconnect" );
	self endon( "nx_off_special" );

	if( !self flip( "special" ) )
		return;

	while( true )
	{
		self GadgetPowerSet( 0, 100 );
		wait 0.25;
	}
}

toggle_ignore()
{
	if( self flip( "ignore" ) )
		self zm_utility::increment_ignoreme();
	else
		self zm_utility::decrement_ignoreme();
}

// left stick flies, X goes up, Circle goes down, L3 goes faster
toggle_noclip()
{
	self endon( "disconnect" );
	self endon( "nx_off_noclip" );

	if( !self flip( "noclip" ) )
		return;

	carrier = Spawn( "script_origin", self.origin );
	self PlayerLinkTo( carrier );
	self thread noclip_off( carrier );

	while( true )
	{
		wait 0.05;
		if( self.nx_open )
			continue;

		speed = 22;
		if( self SprintButtonPressed() )
			speed = 60;

		stick = self GetNormalizedMovement();
		look = self GetPlayerAngles();
		step = VectorScale( AnglesToForward( look ), stick[ 0 ] * speed );
		step = step + VectorScale( AnglesToRight( look ), stick[ 1 ] * speed );

		if( self JumpButtonPressed() )
			step = step + ( 0, 0, speed );
		if( self StanceButtonPressed() )
			step = step - ( 0, 0, speed );

		carrier.origin = carrier.origin + step;
	}
}

noclip_off( carrier )
{
	self endon( "disconnect" );
	self waittill( "nx_off_noclip" );
	self Unlink();
	carrier Delete();
}

set_speed( value )
{
	self.nx_val[ "speed" ] = value;
	self notify( "nx_speed" );
	self endon( "nx_speed" );
	self endon( "disconnect" );

	self SetMoveSpeedScale( value );
	while( value != 1 )
	{
		wait 0.5;
		self SetMoveSpeedScale( value );
	}
}

toggle_jump()
{
	self endon( "disconnect" );
	self endon( "nx_off_jump" );

	if( !self flip( "jump" ) )
		return;

	while( true )
	{
		wait 0.05;
		if( self.nx_open || !self JumpButtonPressed() || !self IsOnGround() )
			continue;

		v = self GetVelocity();
		self SetOrigin( self.origin + ( 0, 0, 5 ) );
		self SetVelocity( ( v[ 0 ], v[ 1 ], 850 ) );
		wait 0.3;
	}
}

toggle_moon()
{
	self endon( "disconnect" );
	self endon( "nx_off_moon" );

	if( !self flip( "moon" ) )
		return;

	while( true )
	{
		wait 0.05;
		if( !self.nx_open && self JumpButtonPressed() )
			self SetVelocity( self GetVelocity() + ( 0, 0, 60 ) );
	}
}

toggle_gravity()
{
	if( self flip( "gravity" ) )
		self SetPlayerGravity( 200 );
	else
		self ClearPlayerGravity();
}

toggle_third()
{
	if( self flip( "third" ) )
		self SetClientThirdPerson( 1 );
	else
		self SetClientThirdPerson( 0 );
}

toggle_ghost()
{
	if( self flip( "ghost" ) )
		self Ghost();
	else
		self Show();
}

revive_player( player )
{
	if( player laststand::player_is_in_laststand() )
	{
		player zm_laststand::auto_revive( self );
		self tell( "Back up" );
	}
	else
		self tell( "You're not down" );
}

// --- field of view

// The game can put this back by itself when you spawn or zoom, so it is kept set.
set_fov( value )
{
	self.nx_val[ "fov" ] = value;
	self notify( "nx_fov" );
	self endon( "nx_fov" );
	self endon( "disconnect" );

	self thread tell( "Field of view set" );
	while( true )
	{
		self apply_fov();
		wait 1;
	}
}

apply_fov()
{
	if( self is_on( "fovalt" ) )
	{
		SetDvar( "cg_fov_default", 80 );
		SetDvar( "cg_fovScale", self.nx_val[ "fov" ] / 80 );
	}
	else
	{
		SetDvar( "cg_fovScale", 1 );
		SetDvar( "cg_fov_default", self.nx_val[ "fov" ] );
	}
}

// a second way to widen the view, in case the console ignores the first one
toggle_fovalt()
{
	self flip( "fovalt" );
	self set_fov( self.nx_val[ "fov" ] );
}

set_gunfov( value )
{
	self.nx_val[ "gunfov" ] = value;
	if( value == 0 )
		value = self.nx_gunfov_start;
	SetDvar( "cg_fov", value );
}

// --- weapons

give_gun( weapon, packed )
{
	give = weapon;
	if( packed )
		give = packed_version( weapon );

	self take_gun( weapon );
	self zm_weapons::weapon_give( give, packed, false, true, true );

	if( packed )
		self tell( "Pack-a-Punched and ready" );
	else
		self tell( "It's in your hands" );
}

// takes both the regular and the upgraded version, so you never hold two of one gun
take_gun( base )
{
	packed = packed_version( base );
	held = self GetWeaponsListPrimaries();

	for( i = 0; i < held.size; i++ )
	{
		root = zm_weapons::get_nonalternate_weapon( held[ i ] ).rootweapon;
		if( root == base || ( isdefined( packed ) && root == packed ) )
			self zm_weapons::weapon_take( held[ i ] );
	}
}

pack_gun()
{
	weapon = self GetCurrentWeapon();

	if( zm_weapons::is_weapon_upgraded( weapon ) )
	{
		self tell( "Already Pack-a-Punched" );
		return;
	}

	base = zm_weapons::get_base_weapon( weapon );
	if( weapon == level.weaponnone || !isdefined( packed_version( base ) ) )
	{
		self tell( "This one can't be upgraded" );
		return;
	}

	self give_gun( base, true );
}

unpack_gun()
{
	weapon = self GetCurrentWeapon();
	if( !zm_weapons::is_weapon_upgraded( weapon ) )
	{
		self tell( "It isn't Pack-a-Punched" );
		return;
	}

	self give_gun( zm_weapons::get_base_weapon( weapon ), false );
}

give_special( weapon )
{
	self zm_weapons::weapon_give( weapon, false, false, true, true );
	if( zm_utility::is_hero_weapon( weapon ) )
		self GadgetPowerSet( 0, 100 );
	self tell( "It's yours" );
}

set_aat( name )
{
	weapon = self GetCurrentWeapon();
	if( !zm_weapons::weapon_supports_aat( weapon ) )
	{
		self tell( "Pack-a-Punch this gun first" );
		return;
	}

	if( name == "none" )
	{
		self thread aat::remove( weapon );
		self clientfield::set_to_player( "aat_current", level.aat[ "none" ].clientfield_index );
		self tell( "Ammo type removed" );
		return;
	}

	self thread aat::acquire( weapon, name );
	self tell( "Ammo type loaded" );
}

refill_ammo()
{
	self fill_all();
	self tell( "All topped up" );
}

fill_all()
{
	held = self GetWeaponsListPrimaries();
	for( i = 0; i < held.size; i++ )
		self fill_gun( held[ i ] );

	self top_up( self zm_utility::get_player_lethal_grenade() );
	self top_up( self zm_utility::get_player_tactical_grenade() );
}

toggle_carry()
{
	if( self flip( "carry" ) )
		self.get_player_weapon_limit = ::carry_limit;
	else
		self.get_player_weapon_limit = undefined;
}

carry_limit( player )
{
	return 6;
}

drop_gun()
{
	weapon = self GetCurrentWeapon();
	held = self GetWeaponsListPrimaries();
	if( weapon == level.weaponnone || held.size < 2 )
	{
		self tell( "You need one gun" );
		return;
	}

	self zm_weapons::weapon_take( weapon );
	held = self GetWeaponsListPrimaries();
	self SwitchToWeapon( held[ 0 ] );
	self tell( "Gone" );
}

// --- camos

// Puts a camo on the gun in your hands. It only lasts for the match and nothing
// on your account changes.
set_camo( number )
{
	self.nx_val[ "camo" ] = number;
	self.nx_worn = [];

	weapon = self GetCurrentWeapon();
	if( !self takes_camo( weapon ) )
	{
		self tell( "Hold a regular gun first" );
		return;
	}

	self wear_camo( weapon );
	self tell( "Fresh paint" );
}

// perk bottles, knives and special weapons are left alone
takes_camo( weapon )
{
	if( weapon == level.weaponnone || self.is_drinking > 0 )
		return false;
	if( zm_utility::is_hero_weapon( weapon ) || zm_utility::is_offhand_weapon( weapon ) || zm_utility::is_melee_weapon( weapon ) )
		return false;
	return isdefined( level.zombie_weapons[ zm_weapons::get_base_weapon( weapon ) ] );
}

// hands the same gun back with new paint and the same ammo
wear_camo( weapon )
{
	clip = self GetWeaponAmmoClip( weapon );
	stock = self GetWeaponAmmoStock( weapon );
	parts = self GetPlayerAttachmentCosmeticVariantIndexes( weapon );

	self TakeWeapon( weapon );
	self GiveWeapon( weapon, self CalcWeaponOptions( self.nx_val[ "camo" ], 0, 0 ), parts );
	self SetWeaponAmmoClip( weapon, clip );
	self SetWeaponAmmoStock( weapon, stock );
	self SwitchToWeapon( weapon );

	self.nx_worn[ weapon.name ] = self GetWeaponOptions( weapon );
}

// paints any gun you pick up or switch to
toggle_camoall()
{
	self endon( "disconnect" );
	self endon( "nx_off_camoall" );

	if( !self flip( "camoall" ) )
		return;

	if( self.nx_val[ "camo" ] == 0 )
		self.nx_val[ "camo" ] = 17;

	while( true )
	{
		weapon = self GetCurrentWeapon();
		if( self takes_camo( weapon ) )
		{
			worn = self.nx_worn[ weapon.name ];
			if( !isdefined( worn ) || worn != self GetWeaponOptions( weapon ) )
				self wear_camo( weapon );
		}
		wait 0.5;
	}
}

// --- perks

toggle_perk( perk )
{
	if( self HasPerk( perk ) )
	{
		self stop_perk( perk );
		self tell( "Perk removed" );
		return;
	}

	self zm_perks::give_perk( perk, false );
	self tell( "Perk added" );
}

// lets go of a perk even while Keep Perks When Down is on
stop_perk( perk )
{
	keep = self._retain_perks;
	self._retain_perks = undefined;
	self notify( perk + "_stop" );
	wait 0.05;
	self._retain_perks = keep;
}

all_perks( player )
{
	player zm_utility::give_player_all_perks();
	self tell( "All perks added" );
}

remove_perks()
{
	perks = self zm_perks::get_perk_array();
	for( i = 0; i < perks.size; i++ )
		self stop_perk( perks[ i ] );
	self tell( "All perks removed" );
}

toggle_keep()
{
	if( self flip( "keep" ) )
		self._retain_perks = true;
	else
		self._retain_perks = undefined;
}

// --- power-ups, gobblegums, points

drop_powerup( name )
{
	look = self GetPlayerAngles();
	ahead = AnglesToForward( ( 0, look[ 1 ], 0 ) );
	level thread zm_powerups::specific_powerup_drop( name, self.origin + VectorScale( ahead, 80 ) );
	self tell( "Dropped in front of you" );
}

rain_powerups()
{
	self endon( "disconnect" );
	self thread tell( "Look up" );

	names = drop_names();
	for( i = 0; i < 8 && names.size > 0; i++ )
	{
		spot = self.origin + ( Cos( i * 45 ) * 110, Sin( i * 45 ) * 110, 0 );
		level thread zm_powerups::specific_powerup_drop( names[ RandomInt( names.size ) ], spot );
		wait 0.15;
	}
}

give_gum( name )
{
	self thread bgb::give( name );
	self tell( "Chewing" );
}

give_points( amount )
{
	self zm_score::add_to_player_score( amount );
	self tell( "Points added" );
}

set_points( amount )
{
	self.score = amount;
	self.pers[ "score" ] = amount;
	self tell( "Points set" );
}

// --- rounds

skip_rounds( amount )
{
	self goto_round( level.round_number + amount );
}

goto_round( round )
{
	if( round < 1 )
		round = 1;
	if( round > 255 )
		round = 255;

	level thread zm_utility::zombie_goto_round( round );
	self tell( "Changing rounds" );
}

finish_round()
{
	level.zombie_total = 0;
	self kill_zombies();
}

// --- zombies

is_walker( zombie )
{
	return isdefined( zombie ) && IsAlive( zombie ) && isdefined( zombie.archetype ) && zombie.archetype == "zombie";
}

kill_zombies()
{
	zombies = zombie_utility::get_round_enemy_array();
	for( i = 0; i < zombies.size; i++ )
	{
		if( isdefined( zombies[ i ] ) && IsAlive( zombies[ i ] ) )
			zombies[ i ] DoDamage( zombies[ i ].health + 666, zombies[ i ].origin, self );
	}
	self tell( "All clear" );
}

toggle_freeze()
{
	self endon( "disconnect" );
	self endon( "nx_off_freeze" );

	if( !self flip( "freeze" ) )
		return;

	self thread freeze_off();
	while( true )
	{
		zombies = zombie_utility::get_round_enemy_array();
		for( i = 0; i < zombies.size; i++ )
		{
			if( !is_walker( zombies[ i ] ) || zombies[ i ] IsPaused() )
				continue;
			zombies[ i ] thread thaw_when_dead();
			zombies[ i ] SetEntityPaused( 1 );
		}
		wait 0.25;
	}
}

freeze_off()
{
	self endon( "disconnect" );
	self waittill( "nx_off_freeze" );

	zombies = zombie_utility::get_round_enemy_array();
	for( i = 0; i < zombies.size; i++ )
	{
		if( isdefined( zombies[ i ] ) && zombies[ i ] IsPaused() )
			zombies[ i ] SetEntityPaused( 0 );
	}
}

thaw_when_dead()
{
	self waittill( "death" );
	if( isdefined( self ) && self IsPaused() )
		self SetEntityPaused( 0 );
}

toggle_onehit()
{
	self.personal_instakill = self flip( "onehit" );
}

toggle_nospawn()
{
	if( self flip( "nospawn" ) )
		level flag::clear( "spawn_zombies" );
	else
		level flag::set( "spawn_zombies" );
}

set_zspeed( speed )
{
	self.nx_val[ "zspeed" ] = speed;
	self notify( "nx_zspeed" );
	self endon( "nx_zspeed" );
	self endon( "disconnect" );

	while( true )
	{
		zombies = zombie_utility::get_round_enemy_array();
		for( i = 0; i < zombies.size; i++ )
			set_one_zspeed( zombies[ i ], speed );

		if( speed == "normal" )
			return;
		wait 0.5;
	}
}

set_one_zspeed( zombie, speed )
{
	if( !is_walker( zombie ) )
		return;

	if( speed == "normal" )
	{
		if( isdefined( zombie.nx_speed ) )
		{
			zombie.nx_speed = undefined;
			zombie zombie_utility::set_zombie_run_cycle_restore_from_override();
		}
		return;
	}

	if( isdefined( zombie.nx_speed ) && zombie.nx_speed == speed )
		return;

	zombie.nx_speed = speed;
	zombie.zombie_move_speed_override = undefined;
	zombie zombie_utility::set_zombie_run_cycle_override_value( speed );
}

bring_zombies()
{
	spot = self aim_spot();
	zombies = zombie_utility::get_round_enemy_array();

	for( i = 0; i < zombies.size; i++ )
	{
		if( is_walker( zombies[ i ] ) )
			zombies[ i ] ForceTeleport( spot + ( Cos( i * 30 ) * 50, Sin( i * 30 ) * 50, 0 ), zombies[ i ].angles );
	}
	self tell( "Here they come" );
}

launch_zombies()
{
	zombies = zombie_utility::get_round_enemy_array();
	for( i = 0; i < zombies.size; i++ )
	{
		if( !is_walker( zombies[ i ] ) )
			continue;

		self fling( zombies[ i ] );
	}
	self tell( "Liftoff" );
}

// --- map

power_on()
{
	level thread zm_power::turn_power_on_and_open_doors();
	self tell( "Power is on" );
}

open_doors()
{
	self endon( "disconnect" );
	self thread tell( "Opening everything" );

	SetDvar( "zombie_unlock_all", 1 );
	self open_group( "zombie_door" );
	self open_group( "zombie_airlock_buy" );
	self open_group( "zombie_debris" );
	wait 0.5;
	SetDvar( "zombie_unlock_all", 0 );
}

open_group( name )
{
	doors = GetEntArray( name, "targetname" );
	for( i = 0; i < doors.size; i++ )
	{
		if( !isdefined( doors[ i ] ) || ( isdefined( doors[ i ]._door_open ) && doors[ i ]._door_open ) )
			continue;
		doors[ i ] notify( "trigger", self, true );
		wait 0.05;
	}
}

toggle_cheapbox()
{
	cheap = self flip( "cheapbox" );
	for( i = 0; i < level.chests.size; i++ )
	{
		if( cheap )
			level.chests[ i ].zombie_cost = 10;
		else
			level.chests[ i ].zombie_cost = level.chests[ i ].old_cost;
	}
}

toggle_stillbox()
{
	if( self flip( "stillbox" ) )
		SetDvar( "magic_chest_movable", "0" );
	else
		SetDvar( "magic_chest_movable", "1" );
}

// --- teleport

aim_spot()
{
	eye = self GetEye();
	ahead = eye + VectorScale( AnglesToForward( self GetPlayerAngles() ), 10000 );
	trace = BulletTrace( eye, ahead, 0, self );
	return trace[ "position" ];
}

go_to_aim()
{
	self go_near( self aim_spot() );
}

save_spot()
{
	self.nx_spot = self.origin;
	self.nx_spot_look = self GetPlayerAngles();
	self tell( "Spot saved" );
}

load_spot()
{
	if( !isdefined( self.nx_spot ) )
	{
		self tell( "Save a spot first" );
		return;
	}
	self SetOrigin( self.nx_spot );
	self SetPlayerAngles( self.nx_spot_look );
}

go_to_box()
{
	if( !isdefined( level.chests ) || !isdefined( level.chest_index ) )
	{
		self tell( "No box on this map" );
		return;
	}
	self go_near( level.chests[ level.chest_index ].origin );
}

go_to_pack()
{
	packs = GetEntArray( "pack_a_punch", "script_noteworthy" );
	if( packs.size == 0 )
	{
		self tell( "Can't find it on this map" );
		return;
	}
	self go_near( packs[ 0 ].origin );
}

// lands you on the closest bit of floor that zombies can walk on
go_near( origin )
{
	spot = GetClosestPointOnNavMesh( origin, 200, 24 );
	if( !isdefined( spot ) )
	{
		self tell( "No safe spot there" );
		return;
	}
	self SetOrigin( spot + ( 0, 0, 4 ) );
}

// --- fun

toggle_boom()
{
	self endon( "disconnect" );
	self endon( "nx_off_boom" );

	if( !self flip( "boom" ) )
		return;

	while( true )
	{
		self waittill( "weapon_fired" );
		spot = self aim_spot();
		if( isdefined( level._effect[ "def_explosion" ] ) )
			PlayFX( level._effect[ "def_explosion" ], spot );
		RadiusDamage( spot, 180, 3000, 1000, self, "MOD_EXPLOSIVE" );
		Earthquake( 0.25, 0.4, spot, 500 );
	}
}

set_bullets( name )
{
	self.nx_val[ "bullets" ] = name;
	self notify( "nx_bullets" );
	self endon( "nx_bullets" );
	self endon( "disconnect" );

	if( name == "normal" )
		return;

	weapon = GetWeapon( name );
	while( true )
	{
		self waittill( "weapon_fired" );
		eye = self GetEye();
		ahead = AnglesToForward( self GetPlayerAngles() );
		MagicBullet( weapon, eye + VectorScale( ahead, 40 ), eye + VectorScale( ahead, 10000 ), self );
	}
}

toggle_aim()
{
	self endon( "disconnect" );
	self endon( "nx_off_aim" );

	if( !self flip( "aim" ) )
		return;

	while( true )
	{
		wait 0.05;
		if( self.nx_open || !self AdsButtonPressed() )
			continue;

		zombie = self closest_zombie();
		if( isdefined( zombie ) )
			self SetPlayerAngles( VectorToAngles( zombie GetTagOrigin( "j_head" ) - self GetEye() ) );
	}
}

closest_zombie()
{
	best = undefined;
	best_far = 9000000;
	eye = self GetEye();
	zombies = zombie_utility::get_round_enemy_array();

	for( i = 0; i < zombies.size; i++ )
	{
		if( !is_walker( zombies[ i ] ) )
			continue;

		head = zombies[ i ] GetTagOrigin( "j_head" );
		if( !isdefined( head ) )
			continue;

		far = DistanceSquared( eye, head );
		if( far < best_far && SightTracePassed( eye, head, 0, self ) )
		{
			best = zombies[ i ];
			best_far = far;
		}
	}

	return best;
}

// --- everyone in the game

everyone( what )
{
	players = GetPlayers();
	for( i = 0; i < players.size; i++ )
	{
		switch( what )
		{
			case "points":
				players[ i ] zm_score::add_to_player_score( 10000 );
				break;
			case "perks":
				players[ i ] zm_utility::give_player_all_perks();
				break;
			case "ammo":
				players[ i ] fill_all();
				break;
			case "revive":
				if( players[ i ] laststand::player_is_in_laststand() )
					players[ i ] zm_laststand::auto_revive( self );
				break;
			case "bring":
				if( players[ i ] != self )
					players[ i ] SetOrigin( self.origin );
				break;
		}
	}
	self tell( "Done for everyone" );
}

// --- how the menu looks

set_look( choice )
{
	self.nx_val[ "look" ] = choice;
	self paint_look( 0.25 );
}

toggle_rgb()
{
	self flip( "rgb" );
	self paint_look( 0.25 );
}

set_place( choice )
{
	self.nx_val[ "place" ] = choice;

	for( i = 0; i < self.nx_pieces.size; i++ )
		self change_place( self.nx_pieces[ i ] );
	for( i = 0; i < self.nx_rows.size; i++ )
		self change_place( self.nx_rows[ i ] );

	self pop_in( 0.2 );
	self show_page( 0.5 );
}

change_place( e )
{
	e.horzalign = self place_align();
	e.nx_x = self place_x( e.nx_from );
}

// Gets you back up a second after you go down. The game can't end while this is on
toggle_autorevive()
{
	if( !self flip( "autorevive" ) )
	{
		zm_utility::decrement_no_end_game_check();
		return;
	}

	self endon( "disconnect" );
	self endon( "nx_off_autorevive" );
	zm_utility::increment_no_end_game_check();

	while( true )
	{
		if( self laststand::player_is_in_laststand() )
		{
			wait 1;
			if( self laststand::player_is_in_laststand() )
				self zm_laststand::auto_revive( self );
		}
		wait 0.25;
	}
}

toggle_sprint()
{
	self keep_trait( "sprint", "specialty_unlimitedsprint" );
}

toggle_nofall()
{
	self keep_trait( "nofall", "specialty_fallheight" );
}

// Going down takes these away, so it keeps handing them back
keep_trait( key, trait )
{
	if( !self flip( key ) )
	{
		self UnsetPerk( trait );
		return;
	}

	self endon( "disconnect" );
	self endon( "nx_off_" + key );
	while( true )
	{
		if( !self HasPerk( trait ) )
			self SetPerk( trait );
		wait 1;
	}
}

toggle_nolimit()
{
	if( self flip( "nolimit" ) )
	{
		self.nx_perk_limit = level.perk_purchase_limit;
		level.perk_purchase_limit = 99;
	}
	else
		level.perk_purchase_limit = self.nx_perk_limit;

	players = GetPlayers();
	for( i = 0; i < players.size; i++ )
		players[ i ].player_perk_purchase_limit = undefined;
}

// The power-ups this map can really drop
drop_names()
{
	names = [];
	for( i = 0; i < level.nx_drops.size; i++ )
	{
		if( isdefined( level.zombie_powerups[ level.nx_drops[ i ].name ] ) )
			names[ names.size ] = level.nx_drops[ i ].name;
	}
	return names;
}

toggle_dropgun()
{
	if( !self flip( "dropgun" ) )
		return;

	self endon( "disconnect" );
	self endon( "nx_off_dropgun" );
	names = drop_names();
	while( names.size > 0 )
	{
		self waittill( "weapon_fired" );
		level thread zm_powerups::specific_powerup_drop( names[ RandomInt( names.size ) ], self aim_spot() );
		wait 1;
	}
}

toggle_rich()
{
	if( !self flip( "rich" ) )
		return;

	self endon( "disconnect" );
	self endon( "nx_off_rich" );
	while( true )
	{
		if( self.score < 100000 )
			self zm_score::add_to_player_score( 100000 );
		wait 0.5;
	}
}

// Kills the rest and stops more from coming, so the round waits on the last one
leave_one()
{
	level.zombie_total = 0;
	zombies = zombie_utility::get_round_enemy_array();
	for( i = 1; i < zombies.size; i++ )
	{
		if( isdefined( zombies[ i ] ) && IsAlive( zombies[ i ] ) )
			zombies[ i ] DoDamage( zombies[ i ].health + 666, zombies[ i ].origin, self );
	}
	self tell( "One left" );
}

make_crawlers()
{
	zombies = zombie_utility::get_round_enemy_array();
	for( i = 0; i < zombies.size; i++ )
	{
		if( !is_walker( zombies[ i ] ) )
			continue;
		if( isdefined( zombies[ i ].missinglegs ) && zombies[ i ].missinglegs )
			continue;
		zombies[ i ] zombie_utility::makezombiecrawler( true );
	}
	self tell( "Legs gone" );
}

burn_zombies()
{
	zombies = zombie_utility::get_round_enemy_array();
	for( i = 0; i < zombies.size; i++ )
	{
		if( is_walker( zombies[ i ] ) )
			zombies[ i ] thread zombie_death::flame_death_fx();
	}
	self tell( "Burning" );
}

pop_heads()
{
	zombies = zombie_utility::get_round_enemy_array();
	for( i = 0; i < zombies.size; i++ )
	{
		if( is_walker( zombies[ i ] ) )
			zombies[ i ] thread zombie_utility::zombie_head_gib( self );
	}
	self tell( "Heads off" );
}

set_zlimit( amount )
{
	self.nx_val[ "zlimit" ] = amount;
	level.zombie_ai_limit = amount;
	level.zombie_actor_limit = amount + 7;
}

open_windows()
{
	level thread zm_blockers::open_all_zbarriers();
	self tell( "Every window is open" );
}

end_game()
{
	self close_menu();
	level notify( "end_game" );
}

toggle_warpgun()
{
	if( !self flip( "warpgun" ) )
		return;

	self endon( "disconnect" );
	self endon( "nx_off_warpgun" );
	while( true )
	{
		self waittill( "weapon_fired" );
		self go_to_aim();
	}
}

// Anything that gets close gets thrown back
toggle_field()
{
	if( !self flip( "field" ) )
		return;

	self endon( "disconnect" );
	self endon( "nx_off_field" );
	while( true )
	{
		zombies = zombie_utility::get_round_enemy_array();
		for( i = 0; i < zombies.size; i++ )
		{
			if( is_walker( zombies[ i ] ) && DistanceSquared( zombies[ i ].origin, self.origin ) < 32400 )
				self fling( zombies[ i ] );
		}
		wait 0.1;
	}
}

fling( zombie )
{
	push = VectorScale( VectorNormalize( zombie.origin - self.origin ), 90 );
	zombie DoDamage( zombie.health + 666, zombie.origin, self );
	zombie StartRagdoll();
	zombie LaunchRagdoll( push + ( 0, 0, 150 ) );
}

set_gspeed( value )
{
	SetSlowMotion( self.nx_val[ "gspeed" ], value, 0.5 );
	self.nx_val[ "gspeed" ] = value;
}

toggle_allgod()
{
	if( !self flip( "allgod" ) )
	{
		players = GetPlayers();
		for( i = 0; i < players.size; i++ )
			players[ i ] DisableInvulnerability();
		return;
	}

	self endon( "disconnect" );
	self endon( "nx_off_allgod" );
	while( true )
	{
		players = GetPlayers();
		for( i = 0; i < players.size; i++ )
			players[ i ] EnableInvulnerability();
		wait 0.5;
	}
}

toggle_allammo()
{
	if( !self flip( "allammo" ) )
		return;

	self endon( "disconnect" );
	self endon( "nx_off_allammo" );
	while( true )
	{
		players = GetPlayers();
		for( i = 0; i < players.size; i++ )
			players[ i ] fill_gun( players[ i ] GetCurrentWeapon() );
		wait 0.1;
	}
}
