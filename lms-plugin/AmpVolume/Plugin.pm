package Plugins::AmpVolume::Plugin;

use strict;
use base qw(Slim::Plugin::Base);

use Slim::Control::Jive;
use Slim::Control::Request;
use Slim::Player::Client;
use Slim::Utils::Prefs;
use Slim::Web::HTTP::CSRF;
use Slim::Web::HTTP;
use Slim::Web::Pages;

my $prefs = preferences('plugin.ampvolume');
my $jiveMainMenu;

sub getDisplayName {
	return 'PLUGIN_AMPVOLUME';
}

sub initPlugin {
	my $class = shift;

	$prefs->init({
		targetPlayers => [],
	});

	$class->SUPER::initPlugin(@_);

	Slim::Control::Request::addDispatch(
		['ampvolume', '_direction'],
		[1, 0, 0, \&ampVolumeCommand]
	);
	$prefs->setChange(\&refreshAmpMenus, 'targetPlayers');

	require Plugins::AmpVolume::Settings;
	Plugins::AmpVolume::Settings->new;
}

sub postinitPlugin {
	$jiveMainMenu = \&Slim::Control::Jive::mainMenu;
	no warnings 'redefine';
	*Slim::Control::Jive::mainMenu = \&mainMenuWithAmpVolume;
}

sub refreshAmpMenus {
	for my $client (Slim::Player::Client::clients()) {
		Slim::Control::Jive::mainMenu($client);
	}
}

sub webPages {
	Slim::Web::Pages->addPageFunction(
		'plugins/AmpVolume/index.html',
		\&webHandler
	);
	Slim::Web::Pages->addPageLinks(
		'plugins',
		{'PLUGIN_AMPVOLUME' => 'plugins/AmpVolume/index.html'}
	);
	Slim::Web::HTTP::CSRF->protectCommand('ampvolume', ['up', 'down']);
}

sub mainMenuWithAmpVolume {
	my ($client, $direct) = @_;
	my $menu = $jiveMainMenu->(@_);
	return $menu unless ref($menu) eq 'ARRAY' && $client;

	my $ampMenu = isTargetPlayer($client) ? ampVolumeMenu() : [];
	if ($direct) {
		push @$menu, @$ampMenu;
	} elsif (@$ampMenu) {
		Slim::Control::Request::notifyFromArray(
			$client,
			['menustatus', $ampMenu, 'add', $client->id]
		);
	} else {
		my $removed = [
			{ id => 'pluginAmpVolumeUp' },
			{ id => 'pluginAmpVolumeDown' },
		];
		Slim::Control::Request::notifyFromArray(
			$client,
			['menustatus', $removed, 'remove', $client->id]
		);
	}

	return $menu;
}

sub ampVolumeMenu {
	return [
		{
			text    => 'Amp Volume +',
			id      => 'pluginAmpVolumeUp',
			node    => 'settingsPlayer',
			weight  => 80,
			actions => {
				do => {
					player => 0,
					cmd    => ['ampvolume', 'up'],
				},
			},
		},
		{
			text    => 'Amp Volume -',
			id      => 'pluginAmpVolumeDown',
			node    => 'settingsPlayer',
			weight  => 81,
			actions => {
				do => {
					player => 0,
					cmd    => ['ampvolume', 'down'],
				},
			},
		},
	];
}

sub isTargetPlayer {
	my $client = shift;
	return 0 unless $client && $client->can('id');

	my $targetPlayers = $prefs->get('targetPlayers') || [];
	$targetPlayers = [$targetPlayers] unless ref($targetPlayers) eq 'ARRAY';

	my $playerId = lc($client->id || '');
	return scalar grep { defined $_ && lc($_) eq $playerId } @$targetPlayers;
}

sub ampVolumeCommand {
	my $request = shift;
	my $direction = $request->getParam('_direction');

	if (!isTargetPlayer($request->client())
		|| !defined $direction || $direction !~ /^(?:up|down)$/) {
		$request->setStatusBadParams();
		return;
	}

	$request->setStatusDone();
}

sub webHandler {
	my ($client, $params) = @_;

	$params->{'ampPlayerId'} = $client ? $client->id : '';
	$params->{'ampPlayerName'} = $client ? $client->name : '';
	$params->{'ampPlayerIsTarget'} = isTargetPlayer($client);

	return Slim::Web::HTTP::filltemplatefile(
		'plugins/AmpVolume/index.html',
		$params
	);
}

1;
