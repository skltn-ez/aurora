part of 'planner.dart';

/// Steps for adding to the wishlist, moving money in or out, and answering
/// questions about it.
extension WishSteps on Planner {
  List<Step> _addWish(AddWish r, bool fromService) {
    if (r.priceMinor == null) {
      return <Step>[
        AskWishPriceStep(
          name: r.name,
          months: r.months,
          monthlyMinor: r.monthlyMinor,
        ),
      ];
    }
    if (r.months == null && r.monthlyMinor == null) {
      return <Step>[
        AskWishDurationStep(name: r.name, priceMinor: r.priceMinor!),
      ];
    }
    return <Step>[_wishAction(r, fromService)];
  }

  ActStep _wishAction(AddWish r, bool fromService) {
    if (r.months != null) {
      final int months = r.months! < 1 ? 1 : r.months!;
      final String target = wishAddMonths(monthKey(_today), months - 1);
      return ActStep(
        AddWishAction(
          name: r.name,
          priceMinor: r.priceMinor!,
          plan: 'time',
          targetMonth: target,
        ),
        fromService: fromService,
      );
    }
    return ActStep(
      AddWishAction(
        name: r.name,
        priceMinor: r.priceMinor!,
        plan: 'amount',
        monthlyMinor: r.monthlyMinor!,
      ),
      fromService: fromService,
    );
  }

  Future<Step> _wishMoney(WishMoney r, bool fromService) async {
    final List<Wish> open = await _openWishes();
    final WishMatch m = matchWish(r.name, open);
    switch (m) {
      case NoWishMatch():
        return SayStep('There is no wish called "${r.name}".');
      case ManyWishMatch(:final wishes):
        return AskWishPickStep(
          question: _whichWish(wishes),
          wishes: [for (final w in wishes.take(3)) WishPick(w.id, w.name)],
          amountMinor: r.amountMinor,
          back: r.back,
        );
      case FoundWish(:final wish):
        int amount = r.amountMinor;
        var clamped = false;
        if (r.back) {
          final WishPlan plan = await wishes.planForWish(wish.id);
          if (plan.savedMinor <= 0) {
            return SayStep('Nothing is saved for ${wish.name} yet.');
          }
          if (amount > plan.savedMinor) {
            amount = plan.savedMinor;
            clamped = true;
          }
        }
        return ActStep(
          WishMoneyAction(
            wishId: wish.id,
            name: wish.name,
            amountMinor: amount,
            back: r.back,
            clamped: clamped,
          ),
          fromService: fromService,
        );
    }
  }

  Future<List<Step>> wishQuestionById(String wishId) async {
    final Wish? wish = await wishes.wishById(wishId);
    if (wish == null) {
      return const <Step>[SayStep('That wish is no longer there.')];
    }
    return <Step>[SayStep(await _wishSentence(wish))];
  }

  Future<List<Step>> _wishQuestion(WishQuestion r) async {
    if (r.name == null) return _wishList();
    final List<Wish> open = await _openWishes();
    final WishMatch m = matchWish(r.name!, open);
    switch (m) {
      case NoWishMatch():
        return <Step>[SayStep('There is no wish called "${r.name}".')];
      case ManyWishMatch(:final wishes):
        return <Step>[
          AskWishPickStep(
            question: _whichWish(wishes),
            wishes: [for (final w in wishes.take(3)) WishPick(w.id, w.name)],
            questionOnly: true,
          ),
        ];
      case FoundWish(:final wish):
        return <Step>[SayStep(await _wishSentence(wish))];
    }
  }

  Future<List<Step>> _wishList() async {
    final List<Wish> open = await _openWishes();
    if (open.isEmpty) {
      return const <Step>[
        SayStep('Nothing yet. Tell me what you want and what it costs.'),
      ];
    }
    final List<TalkListRow> rows = <TalkListRow>[];
    final List<String> texts = <String>[];
    for (final Wish w in open.take(maxTalkListRows)) {
      final WishPlan plan = await wishes.planForWish(w.id);
      final String right =
          '${formatMinor(plan.savedMinor, currency)} of '
          '${formatMinor(w.priceMinor, currency)}';
      rows.add(
        TalkListRow(
          type: TalkListRowType.wish,
          id: w.id,
          title: w.name,
          right: right,
        ),
      );
      texts.add('${w.name}, $right');
    }
    return <Step>[
      ListStep(
        text: '${texts.join('. ')}.',
        list: TalkList(
          heading: 'Your wishlist',
          kind: TalkListKind.wish,
          day: _today,
          rows: rows,
        ),
      ),
    ];
  }

  Future<String> _wishSentence(Wish wish) async {
    final WishPlan plan = await wishes.planForWish(wish.id);
    if (plan.ready) {
      return '${wish.name}: ${formatMinor(plan.savedMinor, currency)} saved. '
          'You have all of it now!';
    }
    return '${wish.name}: ${formatMinor(plan.savedMinor, currency)} saved, '
        '${formatMinor(plan.leftMinor, currency)} to go, '
        '${formatMinor(plan.monthlyNeedMinor, currency)} a month.';
  }

  Future<List<Wish>> _openWishes() async => <Wish>[
    for (final Wish w in await wishes.wishes())
      if (w.doneDay == null) w,
  ];

  String _whichWish(List<Wish> wishes) {
    final List<String> names = [
      for (final Wish w in wishes.take(3)) w.name,
    ]..sort((String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()));
    if (names.length == 1) return 'Which wish: ${names.single}?';
    return 'Which wish: ${names.sublist(0, names.length - 1).join(', ')} '
        'or ${names.last}?';
  }
}
