import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/app/sign_in_entry_gate.dart';
import 'package:atlas_mobile/core/legal/consent_gate.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/core/session/session_tokens.dart';
import 'package:atlas_mobile/features/intro/intro_gate.dart';
import 'package:atlas_mobile/features/onboarding/onboarding_gate.dart';
import 'package:flutter_test/flutter_test.dart';

const _user = SessionUser(id: 'u1', email: 'a@test.local');

const _signedOut = <AuthState>[
  Unauthenticated(),
  Unauthenticated(SignedOutReason.loggedOut),
  SessionExpired(SignedOutReason.reused),
  Authenticating(),
];
const _signedIn = <AuthState>[Authenticated(_user), Refreshing(_user), LoggingOut(_user)];
const _allStates = <AuthState>[AuthRestoring(), ..._signedOut, ..._signedIn];

const _tabs = [AtlasRoutes.home, AtlasRoutes.wardrobe, AtlasRoutes.outfits, AtlasRoutes.stylist, AtlasRoutes.profile];
const _legal = [AtlasRoutes.privacy, AtlasRoutes.terms];

/// The signed-out screens: the two steps by phone, by e-mail and through Telegram.
const _authPages = [
  AtlasRoutes.phoneSignIn,
  AtlasRoutes.phoneSignInCode,
  AtlasRoutes.emailSignIn,
  AtlasRoutes.emailSignInCode,
  AtlasRoutes.telegramSignIn,
  AtlasRoutes.telegramSignInCode,
  AtlasRoutes.demoSignIn,
];

/// The sign-in methods, from the profile (AU).
const _signInMethodPages = [
  AtlasRoutes.profileSignInMethods,
  AtlasRoutes.profilePhone,
  AtlasRoutes.profilePhoneCode,
  AtlasRoutes.profileEmail,
  AtlasRoutes.profileEmailCode,
  AtlasRoutes.profileMethodProof,
];

/// Every route, plus a full-screen route of a later phase.
const _allLocations = [
  AtlasRoutes.splash,
  ..._authPages,
  AtlasRoutes.onboarding,
  AtlasRoutes.consent,
  ..._tabs,
  ..._legal,
  AtlasRoutes.profileDelete,
  ..._signInMethodPages,
  '/wardrobe-item/abc',
];

/// The user may use the app (no changed legal texts to accept): onboarding decides.
const _ok = ConsentStatus.notRequired;

String _target(AuthState s, ConsentStatus c, OnboardingStatus o, String loc) => authRedirect(s, c, o, loc) ?? loc;

void main() {
  test('no loops: for every state × consent × onboarding status × location the target is stable', () {
    for (final s in _allStates) {
      for (final c in ConsentStatus.values) {
        for (final o in OnboardingStatus.values) {
          for (final loc in _allLocations) {
            final target = _target(s, c, o, loc);
            expect(authRedirect(s, c, o, target), isNull, reason: '$s/$c/$o: $loc → $target → …');
            expect(_allLocations, contains(target));
          }
        }
      }
    }
  });

  test('restoring → splash, whatever the consent and onboarding status', () {
    for (final c in ConsentStatus.values) {
      for (final o in OnboardingStatus.values) {
        for (final loc in _allLocations) {
          expect(_target(const AuthRestoring(), c, o, loc), AtlasRoutes.splash);
        }
      }
    }
  });

  test(
    'signed out → a sign-in page or a legal document; everything else (consent, onboarding, full-screen) → sign-in',
    () {
      for (final s in _signedOut) {
        for (final c in ConsentStatus.values) {
          for (final o in OnboardingStatus.values) {
            for (final loc in _allLocations) {
              final stays = [..._authPages, ..._legal].contains(loc);
              expect(_target(s, c, o, loc), stays ? loc : AtlasRoutes.phoneSignIn, reason: '$s/$c/$o @ $loc');
            }
          }
        }
      }
    },
  );

  test('signed in, either decision pending → splash', () {
    for (final s in _signedIn) {
      for (final loc in _allLocations) {
        for (final c in [ConsentStatus.none, ConsentStatus.checking]) {
          for (final o in OnboardingStatus.values) {
            expect(_target(s, c, o, loc), AtlasRoutes.splash, reason: '$s/$c/$o @ $loc');
          }
        }
        for (final o in [OnboardingStatus.none, OnboardingStatus.checking]) {
          expect(_target(s, _ok, o, loc), AtlasRoutes.splash, reason: '$s/$o @ $loc');
        }
      }
    }
  });

  test('signed in, changed legal texts → the consent screen; only the documents and account deletion stay open', () {
    for (final s in _signedIn) {
      for (final o in OnboardingStatus.values) {
        for (final loc in _allLocations) {
          final stays = [..._legal, AtlasRoutes.profileDelete].contains(loc);
          expect(_target(s, ConsentStatus.required, o, loc), stays ? loc : AtlasRoutes.consent, reason: '$s/$o @ $loc');
        }
      }
    }
  });

  test('accepted: the consent screen leads home, or to onboarding when that is still due', () {
    for (final s in _signedIn) {
      expect(_target(s, _ok, OnboardingStatus.notRequired, AtlasRoutes.consent), AtlasRoutes.home);
      expect(_target(s, _ok, OnboardingStatus.required, AtlasRoutes.consent), AtlasRoutes.onboarding);
    }
  });

  test('signed in, onboarding required → onboarding from everywhere', () {
    for (final s in _signedIn) {
      for (final loc in _allLocations) {
        expect(_target(s, _ok, OnboardingStatus.required, loc), AtlasRoutes.onboarding, reason: '$s @ $loc');
      }
    }
  });

  test(
    'signed in, onboarding done → never splash, auth pages, onboarding or consent; tabs and full-screen routes stay',
    () {
      for (final s in _signedIn) {
        for (final loc in [AtlasRoutes.splash, ..._authPages, AtlasRoutes.onboarding, AtlasRoutes.consent]) {
          expect(_target(s, _ok, OnboardingStatus.notRequired, loc), AtlasRoutes.home);
        }
        for (final loc in [
          ..._tabs,
          ..._legal,
          AtlasRoutes.profileDelete,
          ..._signInMethodPages,
          '/wardrobe-item/abc',
        ]) {
          expect(authRedirect(s, _ok, OnboardingStatus.notRequired, loc), isNull);
        }
      }
    },
  );

  test('a token refresh never moves the user (Authenticated ↔ Refreshing)', () {
    for (final c in ConsentStatus.values) {
      for (final o in OnboardingStatus.values) {
        for (final loc in _allLocations) {
          expect(
            _target(const Refreshing(_user), c, o, loc),
            _target(const Authenticated(_user), c, o, loc),
            reason: '$c/$o @ $loc',
          );
        }
      }
    }
  });

  test('a terminal session error leaves onboarding for sign-in', () {
    expect(
      _target(const SessionExpired(SignedOutReason.revoked), _ok, OnboardingStatus.required, AtlasRoutes.onboarding),
      AtlasRoutes.phoneSignIn,
    );
  });

  group('the update screen (an app older than the server serves)', () {
    test('wins over every state, decision and location, and cannot be left', () {
      for (final s in _allStates) {
        for (final c in ConsentStatus.values) {
          for (final o in OnboardingStatus.values) {
            for (final loc in [..._allLocations, AtlasRoutes.update]) {
              final target = appRedirect(true, IntroStatus.seen, s, c, o, loc) ?? loc;
              expect(target, AtlasRoutes.update, reason: '$s/$c/$o @ $loc');
              expect(appRedirect(true, IntroStatus.seen, s, c, o, target), isNull);
            }
          }
        }
      }
    });

    test('not required: the auth redirect decides, and the update screen itself is left', () {
      for (final s in _allStates) {
        for (final c in ConsentStatus.values) {
          for (final o in OnboardingStatus.values) {
            for (final loc in _allLocations) {
              expect(
                appRedirect(false, IntroStatus.seen, s, c, o, loc),
                authRedirect(s, c, o, loc),
                reason: '$s/$c/$o @ $loc',
              );
            }
            final away = appRedirect(false, IntroStatus.seen, s, c, o, AtlasRoutes.update);
            expect(away, isNot(anyOf(isNull, AtlasRoutes.update)), reason: '$s/$c/$o');
            expect(
              appRedirect(false, IntroStatus.seen, s, c, o, away!),
              isNull,
              reason: '$s/$c/$o: ${AtlasRoutes.update} → $away → …',
            );
          }
        }
      }
    });
  });

  group('the maintenance screen (the owner\'s maintenance mode)', () {
    test('on: wins over every state, decision, location and the slides, and cannot be left', () {
      for (final s in _allStates) {
        for (final c in ConsentStatus.values) {
          for (final o in OnboardingStatus.values) {
            for (final intro in IntroStatus.values) {
              for (final loc in [..._allLocations, AtlasRoutes.maintenance, AtlasRoutes.intro]) {
                final target = appRedirect(false, intro, s, c, o, loc, maintenance: true) ?? loc;
                expect(target, AtlasRoutes.maintenance, reason: '$s/$c/$o/$intro @ $loc');
                expect(appRedirect(false, intro, s, c, o, target, maintenance: true), isNull);
              }
            }
          }
        }
      }
    });

    test('the update screen wins over it', () {
      for (final s in _allStates) {
        for (final loc in [..._allLocations, AtlasRoutes.maintenance]) {
          expect(
            appRedirect(true, IntroStatus.seen, s, _ok, OnboardingStatus.notRequired, loc, maintenance: true) ?? loc,
            AtlasRoutes.update,
            reason: '$s @ $loc',
          );
        }
      }
    });

    test('over: the maintenance screen is left as the splash is, and the auth redirect decides', () {
      for (final s in _allStates) {
        for (final c in ConsentStatus.values) {
          for (final o in OnboardingStatus.values) {
            final away = appRedirect(false, IntroStatus.seen, s, c, o, AtlasRoutes.maintenance);
            expect(away, isNot(anyOf(isNull, AtlasRoutes.maintenance)), reason: '$s/$c/$o');
            expect(away, authRedirect(s, c, o, AtlasRoutes.splash) ?? AtlasRoutes.splash, reason: '$s/$c/$o');
            expect(appRedirect(false, IntroStatus.seen, s, c, o, away!), isNull, reason: '$s/$c/$o → $away');
          }
        }
      }
    });
  });

  group('the intro slides (first launch)', () {
    test('signed out and not seen: the slides, from every location; signing in is never interrupted', () {
      for (final c in ConsentStatus.values) {
        for (final o in OnboardingStatus.values) {
          for (final loc in [..._allLocations, AtlasRoutes.intro]) {
            const s = Unauthenticated();
            expect(appRedirect(false, IntroStatus.required, s, c, o, loc) ?? loc, AtlasRoutes.intro, reason: loc);
            expect(appRedirect(false, IntroStatus.checking, s, c, o, loc) ?? loc, AtlasRoutes.splash, reason: loc);
            for (final other in [const Authenticating(), const AuthRestoring(), ..._signedIn]) {
              // Only a signed-out user is sent to the slides: the target is the one without them.
              expect(
                appRedirect(false, IntroStatus.required, other, c, o, loc) ?? loc,
                appRedirect(false, IntroStatus.seen, other, c, o, loc) ?? loc,
                reason: '$other @ $loc',
              );
            }
          }
        }
      }
    });

    test('seen: the slides are left as the splash is; the update screen still wins', () {
      for (final s in _allStates) {
        for (final c in ConsentStatus.values) {
          for (final o in OnboardingStatus.values) {
            final away = appRedirect(false, IntroStatus.seen, s, c, o, AtlasRoutes.intro);
            expect(away, isNot(anyOf(isNull, AtlasRoutes.intro)), reason: '$s/$c/$o');
            expect(appRedirect(false, IntroStatus.seen, s, c, o, away!), isNull);
            expect(appRedirect(true, IntroStatus.required, s, c, o, AtlasRoutes.intro), AtlasRoutes.update);
          }
        }
      }
    });
  });

  group('the first sign-in screen (R3, AU: the number, else the address, else the closed screen)', () {
    const homes = [AtlasRoutes.phoneSignIn, AtlasRoutes.emailSignIn, AtlasRoutes.signInClosed];

    test('signed out → the first screen from everywhere but the sign-in pages and documents', () {
      for (final home in homes) {
        for (final s in _signedOut) {
          for (final c in ConsentStatus.values) {
            for (final o in OnboardingStatus.values) {
              for (final loc in _allLocations) {
                final stays = [..._authPages, ..._legal].contains(loc);
                final target = authRedirect(s, c, o, loc, signedOutHome: home) ?? loc;
                expect(target, stays ? loc : home, reason: '$s/$c/$o @ $loc');
                expect(authRedirect(s, c, o, target, signedOutHome: home), isNull);
              }
            }
          }
        }
      }
    });

    test('signed in: the sign-in home changes nothing', () {
      for (final s in [const AuthRestoring(), ..._signedIn]) {
        for (final c in ConsentStatus.values) {
          for (final o in OnboardingStatus.values) {
            for (final loc in _allLocations) {
              expect(
                authRedirect(s, c, o, loc, signedOutHome: AtlasRoutes.emailSignIn),
                authRedirect(s, c, o, loc),
                reason: '$s/$c/$o @ $loc',
              );
            }
          }
        }
      }
    });

    test('appRedirect: each entry leads a signed-out user (the intro seen) to its screen', () {
      for (final (entry, home) in const [
        (SignInEntry.phone, AtlasRoutes.phoneSignIn),
        (SignInEntry.email, AtlasRoutes.emailSignIn),
        (SignInEntry.telegram, AtlasRoutes.telegramSignIn),
        (SignInEntry.telegramAttempt, AtlasRoutes.telegramSignInCode),
        (SignInEntry.none, AtlasRoutes.signInClosed),
      ]) {
        for (final s in const <AuthState>[Unauthenticated(), SessionExpired(SignedOutReason.reused)]) {
          for (final loc in [AtlasRoutes.splash, AtlasRoutes.intro, AtlasRoutes.home, AtlasRoutes.onboarding]) {
            expect(
              appRedirect(false, IntroStatus.seen, s, _ok, OnboardingStatus.notRequired, loc, signIn: entry),
              home,
              reason: '$s @ $loc',
            );
          }
        }
      }
    });

    test('appRedirect: the closed screen is left as soon as a way to sign in is known, and only then', () {
      String? from(SignInEntry entry) => appRedirect(
        false,
        IntroStatus.seen,
        const Unauthenticated(),
        _ok,
        OnboardingStatus.notRequired,
        AtlasRoutes.signInClosed,
        signIn: entry,
      );
      expect(from(SignInEntry.none), isNull);
      expect(from(SignInEntry.phone), AtlasRoutes.phoneSignIn);
      expect(from(SignInEntry.email), AtlasRoutes.emailSignIn);
      expect(from(SignInEntry.telegram), AtlasRoutes.telegramSignIn);
      expect(from(SignInEntry.telegramAttempt), AtlasRoutes.telegramSignInCode);
    });

    test('appRedirect: while the choice is pending a signed-out user waits on the splash, but nobody on a '
        'sign-in page or a document is moved', () {
      for (final s in const <AuthState>[Unauthenticated(), SessionExpired(SignedOutReason.reused)]) {
        for (final c in ConsentStatus.values) {
          for (final o in OnboardingStatus.values) {
            for (final loc in _allLocations) {
              final stays = [..._authPages, ..._legal].contains(loc);
              final target = appRedirect(false, IntroStatus.seen, s, c, o, loc, signIn: SignInEntry.pending) ?? loc;
              expect(target, stays ? loc : AtlasRoutes.splash, reason: '$s/$c/$o @ $loc');
              expect(appRedirect(false, IntroStatus.seen, s, c, o, target, signIn: SignInEntry.pending), isNull);
            }
          }
        }
      }
    });

    test(
      'appRedirect: a pending choice changes nothing for a signed-in user, the intro, the update or maintenance',
      () {
        for (final s in _allStates) {
          for (final c in ConsentStatus.values) {
            for (final o in OnboardingStatus.values) {
              for (final loc in _allLocations) {
                final signedOut = s is Unauthenticated || s is SessionExpired;
                if (!signedOut) {
                  expect(
                    appRedirect(false, IntroStatus.seen, s, c, o, loc, signIn: SignInEntry.pending),
                    appRedirect(false, IntroStatus.seen, s, c, o, loc),
                    reason: '$s/$c/$o @ $loc',
                  );
                }
                // The slides are for a signed-out user before any session (a
                // session that ended later waits like any signed-out user).
                if (s is! SessionExpired) {
                  expect(
                    appRedirect(false, IntroStatus.required, s, c, o, loc, signIn: SignInEntry.pending),
                    appRedirect(false, IntroStatus.required, s, c, o, loc),
                  );
                }
                expect(
                  appRedirect(true, IntroStatus.seen, s, c, o, loc, signIn: SignInEntry.pending),
                  appRedirect(true, IntroStatus.seen, s, c, o, loc),
                );
                expect(
                  appRedirect(false, IntroStatus.seen, s, c, o, loc, maintenance: true, signIn: SignInEntry.pending),
                  appRedirect(false, IntroStatus.seen, s, c, o, loc, maintenance: true),
                );
              }
            }
          }
        }
      },
    );
  });
}
