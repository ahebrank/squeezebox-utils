package Plugins::AmpVolume::Settings;

use strict;
use base qw(Slim::Web::Settings);

use Slim::Player::Client;
use Slim::Utils::Prefs;
use Slim::Web::HTTP::CSRF;

my $prefs = preferences('plugin.ampvolume');

sub name {
	return Slim::Web::HTTP::CSRF->protectName('PLUGIN_AMPVOLUME_SETTINGS');
}

sub page {
	return Slim::Web::HTTP::CSRF->protectURI(
		'plugins/AmpVolume/settings/basic.html'
	);
}

sub prefs {
	return ($prefs, qw(targetPlayers));
}

sub beforeRender {
	my ($class, $params) = @_;
	my $targetPlayers = $prefs->get('targetPlayers') || [];
	$targetPlayers = [$targetPlayers] unless ref($targetPlayers) eq 'ARRAY';
	my %selected = map { defined $_ ? ($_ => 1) : () } @$targetPlayers;
	my %known;
	my @players;

	for my $client (Slim::Player::Client::clients()) {
		next unless $client && $client->can('id');

		my $id = $client->id || next;
		$known{$id} = 1;
		push @players, {
			id       => $id,
			name     => $client->name || $id,
			model    => $client->model || '',
			selected => $selected{$id} ? 1 : 0,
		};
	}

	for my $id (keys %selected) {
		next if $known{$id};
		push @players, {
			id       => $id,
			name     => "$id (offline)",
			model    => '',
			selected => 1,
		};
	}

	@players = sort { lc($a->{name}) cmp lc($b->{name}) } @players;
	$params->{'ampPlayers'} = \@players;
}

1;
