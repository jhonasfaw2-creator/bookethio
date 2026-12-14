import 'package:ethio_booking/screens/launch/welcome_film.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the welcome screen offers listing a business', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    int business = 0;
    int explore = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: WelcomeFilm(
          onExplore: () => explore++,
          onSignIn: () {},
          onBusiness: () => business++,
          debugTime: 4,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Explore BOTA'), findsOneWidget);
    await tester.tap(find.text('I have a business'));
    expect(business, 1);
    expect(explore, 0);
  });

  testWidgets('without a business action only Explore shows', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: WelcomeFilm(onExplore: () {}, onSignIn: () {}, debugTime: 4),
      ),
    );
    await tester.pump();
    expect(find.text('I have a business'), findsNothing);
  });
}
