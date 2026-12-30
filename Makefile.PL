use 5.016;
use strict;
use warnings;
use ExtUtils::MakeMaker;
use Alien::Build::MM;

my $abmm = Alien::Build::MM->new;

WriteMakefile(
    $abmm->mm_args(
        NAME               => 'Alien::PJRT',
        DISTNAME           => 'Alien-PJRT',
        AUTHOR             => 'C.J. Collier <cjac@google.com>',
        VERSION_FROM       => 'lib/Alien/PJRT.pm',
        ABSTRACT_FROM      => 'lib/Alien/PJRT.pm',
        LICENSE            => 'perl_5',
        MIN_PERL_VERSION   => '5.016',
        CONFIGURE_REQUIRES => {
            'Alien::Build::MM'    => '0.32',
            'ExtUtils::MakeMaker' => '6.52',
        },
        BUILD_REQUIRES => {
            'Alien::Build::MM' => '0.32',
        },
        PREREQ_PM => {
            'Alien::Base'    => '0.038',
            'Carp'           => '0',
            'File::Basename' => '0',
            'File::Spec'     => '0',
        },
        TEST_REQUIRES => {
            'File::Temp' => '0',
            'Test::Alien' => '0',
            'Test::More' => '0.96',
        },
        META_MERGE => {
            'meta-spec' => { version => 2 },
            resources   => {
                repository => {
                    type => 'git',
                    url  => 'https://github.com/PDLPorters/Alien-PJRT.git',
                    web  => 'https://github.com/PDLPorters/Alien-PJRT',
                },
                bugtracker => {
                    web => 'https://github.com/PDLPorters/Alien-PJRT/issues',
                },
            },
        },
        clean => { FILES => 'Alien-PJRT-* _alien' },
    )
);

sub MY::postamble {
    return $abmm->mm_postamble;
}
