// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get aboutApp => 'About DeliveryFlow';

  @override
  String get activeSession => 'Active session';

  @override
  String get appTitle => 'DeliveryFlow';

  @override
  String get appearanceSection => 'Appearance';

  @override
  String get applyToSelected => 'Apply to selected';

  @override
  String get avgHoursWorkingDay => 'Avg hours / working day';

  @override
  String get avgOrdersPerDay => 'Avg orders / day';

  @override
  String get avgOrdersWorkingDay => 'Avg orders / working day';

  @override
  String get backupCreated => 'Backup created';

  @override
  String get backupData => 'Back up data';

  @override
  String get backupFailed => 'Backup failed';

  @override
  String get backupRestored => 'Backup restored';

  @override
  String get bestDay => 'Best day';

  @override
  String get breakMinutes => 'Break (minutes)';

  @override
  String get breakTime => 'Break time';

  @override
  String get cancel => 'Cancel';

  @override
  String get channelReminders => 'Reminders';

  @override
  String get channelRemindersDesc => 'Schedule, daily and report reminders';

  @override
  String get clearAllConfirmBody =>
      'This permanently deletes all schedules, records and settings. This cannot be undone.';

  @override
  String get clearAllConfirmTitle => 'Delete everything?';

  @override
  String get clearAllData => 'Clear all data';

  @override
  String get close => 'Close';

  @override
  String completeDays(Object count) {
    return '$count complete days';
  }

  @override
  String get confirm => 'Confirm';

  @override
  String get confirmed => 'Confirmed';

  @override
  String get copyDay => 'Copy this day';

  @override
  String get copyToDays => 'Copy to days';

  @override
  String get correctSession => 'Correct manually';

  @override
  String get createSchedule => 'Create schedule';

  @override
  String get csvExported => 'CSV exported';

  @override
  String get currentWeek => 'Current week';

  @override
  String get dailyBreakdown => 'Daily breakdown';

  @override
  String get dailyReminderEnabled => 'Daily reminder';

  @override
  String get dailyReminderTime => 'Daily order reminder';

  @override
  String get dailySummary => 'Daily summary';

  @override
  String get dataSection => 'Data management';

  @override
  String get dayOff => 'Day off';

  @override
  String get defaultBreakLabel => 'Default break (minutes)';

  @override
  String get delete => 'Delete';

  @override
  String get designedBy => 'Designed by';

  @override
  String get designerName => 'eng/Mohamed El Sayed';

  @override
  String get contactLabel => 'Contact';

  @override
  String get navProfile => 'My Account';

  @override
  String get profileSetup => 'Set Up Account';

  @override
  String get fullName => 'Full Name';

  @override
  String get driverRole => 'Delivery Driver';

  @override
  String get changePhoto => 'Change Photo';

  @override
  String get tapToAddPhoto => 'Tap to add photo';

  @override
  String get quickActions => 'Quick actions';

  @override
  String get geoAddressNotFound => 'Couldn\'t find that address on the map.';

  @override
  String get geoPreparingOrder => 'Preparing your order…';

  @override
  String get geoShareFailedBody =>
      'We couldn\'t understand the location shared from the other app. Try sharing it again.';

  @override
  String get geoShareFailedTitle => 'Couldn\'t open the shared location';

  @override
  String get geoShareFailedWithLabelTitle =>
      'Couldn\'t open the shared location';

  @override
  String get geoShareReceivedText => 'Received text:';

  @override
  String get geoShareFailureReason => 'Reason';

  @override
  String get autoNavSection => 'Automatic navigation';

  @override
  String get autoNavInApp => 'In-app';

  @override
  String get autoNavGoogleMaps => 'Google Maps';

  @override
  String get autoNavGoogleMapsDesc =>
      'Shared locations open Google Maps automatically; distance tracking keeps running in the background';

  @override
  String get activeOrderBanner => 'Active order — tracking';

  @override
  String get activeOrderBannerTap => 'Tap to return to the order';

  @override
  String get greetingHello => 'Hello';

  @override
  String get callUs => 'Call us';

  @override
  String get displayNameHint => 'e.g. Ahmed';

  @override
  String get displayNameLabel => 'Display name';

  @override
  String get done => 'Done';

  @override
  String get edit => 'Edit';

  @override
  String get editSchedule => 'Edit schedule';

  @override
  String get elapsedTime => 'Elapsed';

  @override
  String get emptyStateAction => 'Record today\'s orders';

  @override
  String get emptyStateBody =>
      'Start by recording today\'s orders or setting your weekly schedule.';

  @override
  String get emptyStateTitle => 'No records yet';

  @override
  String get endTime => 'End time';

  @override
  String get endOrder => 'End Order';

  @override
  String get exportCsv => 'Export CSV';

  @override
  String get exportRecordsCsv => 'Export records (CSV)';

  @override
  String get finishWork => 'Finish work';

  @override
  String get followUpReminderEnabled => 'Follow-up reminder';

  @override
  String get followUpReminderTime => 'Follow-up reminder';

  @override
  String get shiftEndReminder => 'Shift-end reminder';

  @override
  String get shiftEndReminderDesc =>
      'A reminder at your shift end (from your schedule) to log the day\'s orders';

  @override
  String get friday => 'Friday';

  @override
  String get getStarted => 'Get started';

  @override
  String get greetingAfternoon => 'Good afternoon';

  @override
  String get greetingEvening => 'Good evening';

  @override
  String get greetingMorning => 'Good morning';

  @override
  String get historyTitle => 'History';

  @override
  String get hoursChartTitle => 'Daily working hours';

  @override
  String hoursShort(Object hours) {
    return '${hours}h';
  }

  @override
  String get hoursTitle => 'Working hours';

  @override
  String get howManyOrders => 'How many orders did you complete?';

  @override
  String get enterCountHint => 'Type the number';

  @override
  String get incompleteWeek => 'Incomplete week — some days have no records.';

  @override
  String get invalidBreak => 'Break cannot exceed the shift length.';

  @override
  String get invalidOrderCount => 'Order count cannot be negative.';

  @override
  String get invalidShift =>
      'End time must be after start time (overnight shifts allowed).';

  @override
  String get invalidTimeRange => 'End time must differ from start time.';

  @override
  String get languageSection => 'Language';

  @override
  String get manualEntry => 'Manual entry';

  @override
  String get markDaysOff => 'Mark days off';

  @override
  String get missingRecords => 'Missing records';

  @override
  String get monday => 'Monday';

  @override
  String get navHistory => 'History';

  @override
  String get navHome => 'Home';

  @override
  String get navReports => 'Reports';

  @override
  String get navSchedule => 'Schedule';

  @override
  String get navSettings => 'Settings';

  @override
  String get netHours => 'Net working time';

  @override
  String get next => 'Next';

  @override
  String get nextWeek => 'Next week';

  @override
  String get noData => 'No data';

  @override
  String get noScheduleYet => 'No schedule for this week yet.';

  @override
  String get notesOptional => 'Notes (optional)';

  @override
  String get notifDailyBody =>
      'Record today\'s orders and working hours to keep your weekly report accurate.';

  @override
  String get notifDailyTitle => 'Good evening!';

  @override
  String get notifFollowUpBody => 'You haven\'t recorded today\'s orders yet.';

  @override
  String get notifFollowUpTitle => 'Reminder';

  @override
  String get notifReportBody =>
      'Your weekly report is ready. Review your orders and working hours.';

  @override
  String get notifReportTitle => 'Weekly report ready';

  @override
  String get notifScheduleBody =>
      'Prepare your next work week. Set your Sunday-to-Saturday schedule.';

  @override
  String get notifScheduleTitle => 'Plan next week';

  @override
  String get notificationPermissionNeeded =>
      'Please allow notifications in system settings.';

  @override
  String get notificationsEnabled => 'Enable notifications';

  @override
  String get appLock => 'Lock app with fingerprint';

  @override
  String get appLockDesc =>
      'Require fingerprint or device credentials every time the app returns from the background';

  @override
  String get appLockUnavailable =>
      'No fingerprint or device lock is available on this phone';

  @override
  String get appLockUnlockTitle => 'App locked';

  @override
  String get appLockUnlockHint =>
      'Confirm your identity with fingerprint or device credentials to open the app';

  @override
  String get appLockRetry => 'Try again';

  @override
  String get appLockAuthFailed => 'Verification failed, try again';

  @override
  String get appLockAuthReason => 'Confirm your identity to open DeliveryFlow';

  @override
  String get appLockNoBiometrics =>
      'No fingerprint is enrolled on this phone — enroll one in the phone settings first';

  @override
  String get appLockHardwareUnavailable =>
      'The fingerprint sensor is not available right now — try again';

  @override
  String get appLockLockedOut =>
      'Fingerprint is temporarily locked after too many failed attempts — wait a bit or use the device lock';

  @override
  String get appLockBusy =>
      'A verification is already running — wait a second and try again';

  @override
  String get appLockAuthCancelled =>
      'Verification cancelled — the lock stays off';

  @override
  String get notificationsSection => 'Notifications';

  @override
  String get ok => 'OK';

  @override
  String get onBreak => 'On break';

  @override
  String get onboardingSubtitle =>
      'Your weekly schedule, orders and working hours — all in one place.';

  @override
  String get onboardingTitle => 'Welcome to DeliveryFlow';

  @override
  String get openWeek => 'Open week';

  @override
  String get orderNotesHint => 'Optional notes';

  @override
  String get ordersChartTitle => 'Daily orders';

  @override
  String ordersCount(Object count) {
    return '$count orders';
  }

  @override
  String ordersForDate(Object date) {
    return 'Orders for $date';
  }

  @override
  String get ordersPerHour => 'Orders/hour';

  @override
  String get ordersTitle => 'Daily orders';

  @override
  String get overlapWarning =>
      'You already have an active session. Finish it before starting a new one.';

  @override
  String plannedHours(Object hours) {
    return 'Planned: ${hours}h';
  }

  @override
  String get preferredLanguage => 'Preferred language';

  @override
  String get preferredTheme => 'Preferred theme';

  @override
  String get previousWeek => 'Previous week';

  @override
  String get privacyBody =>
      'DeliveryFlow stores all your data locally on this device. No account is required, no location is tracked, and nothing is sent to any server.';

  @override
  String get privacyInfo => 'Privacy';

  @override
  String get quickBrowseHistory => 'History';

  @override
  String get quickRecordHours => 'Record working hours';

  @override
  String get quickRecordOrders => 'Record today\'s orders';

  @override
  String get quickViewReport => 'Weekly report';

  @override
  String get quickViewSchedule => 'Weekly schedule';

  @override
  String get recordCounts => 'Stored records';

  @override
  String get recordSaved => 'Record saved';

  @override
  String get recordUpdated => 'Record updated';

  @override
  String get recordedDays => 'Recorded days';

  @override
  String get registerError => 'Incorrect code, try again';

  @override
  String get registerHint => 'Enter the registration code';

  @override
  String get registerTitle => 'Registration Code';

  @override
  String get otpVerified => 'Verified successfully';

  @override
  String get remindMeLater => 'Later';

  @override
  String get reminderTimeLabel => 'Daily end-of-day reminder';

  @override
  String reportForWeek(Object end, Object start) {
    return 'Report: $start – $end';
  }

  @override
  String get reportReminderEnabled => 'Report reminder';

  @override
  String get reportReminderTime => 'Weekly report reminder';

  @override
  String get reportTitle => 'Weekly report';

  @override
  String get restoreBackup => 'Restore backup';

  @override
  String get resumeWork => 'Resume work';

  @override
  String get saturday => 'Saturday';

  @override
  String get saturdayPromptBody =>
      'Set your working schedule for next week (Sunday – Saturday).';

  @override
  String get saturdayPromptTitle => 'Plan next week';

  @override
  String get save => 'Save';

  @override
  String get saveRecord => 'Save';

  @override
  String get saveSchedule => 'Save schedule';

  @override
  String scheduleForWeek(Object end, Object start) {
    return 'Schedule for $start – $end';
  }

  @override
  String get scheduleReminderEnabled => 'Schedule reminder';

  @override
  String get scheduleReminderTime => 'Schedule reminder';

  @override
  String get scheduleSaved => 'Schedule saved';

  @override
  String get scheduleSummary => 'Week summary';

  @override
  String get scheduleTitle => 'Weekly schedule';

  @override
  String get scheduledVsActual => 'Scheduled vs actual';

  @override
  String get sessionRestored => 'Previous session restored';

  @override
  String get sessionTimer => 'Work timer';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get shareSummary => 'Share summary';

  @override
  String get skip => 'Skip';

  @override
  String get startTime => 'Start time';

  @override
  String get startWork => 'Start work';

  @override
  String get sunday => 'Sunday';

  @override
  String get takeBreak => 'Take a break';

  @override
  String get testNotification => 'Send test notification';

  @override
  String get testNotificationSent => 'Test notification sent';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeLight => 'Light';

  @override
  String get themeSystem => 'System default';

  @override
  String get thursday => 'Thursday';

  @override
  String get todayHours => 'Today\'s hours';

  @override
  String get todayOrders => 'Today\'s orders';

  @override
  String get totalOrders => 'Total orders';

  @override
  String totalPlannedHours(Object hours) {
    return 'Total planned: ${hours}h';
  }

  @override
  String get totalPlannedHoursLabel => 'Planned hours';

  @override
  String get totalRecordedHours => 'Recorded hours';

  @override
  String get tuesday => 'Tuesday';

  @override
  String get unrecorded => 'Not recorded';

  @override
  String get versionLabel => 'Version';

  @override
  String get vsLastWeek => 'vs last week';

  @override
  String get wednesday => 'Wednesday';

  @override
  String weekCardRange(Object end, Object start) {
    return '$start – $end';
  }

  @override
  String get weekHours => 'This week\'s hours';

  @override
  String get weekOrders => 'This week\'s orders';

  @override
  String get weeklyGoalProgress => 'Weekly goal';

  @override
  String get weeklyHoursGoal => 'Weekly working-hours goal (optional)';

  @override
  String get weeklyHoursGoalLabel => 'Weekly hours goal';

  @override
  String get weeklyOrderGoal => 'Weekly order goal (optional)';

  @override
  String get weeklyOrderGoalLabel => 'Weekly order goal';

  @override
  String get workEnd => 'Work end';

  @override
  String get workPrefsSection => 'Work preferences';

  @override
  String get workStart => 'Work start';

  @override
  String get workingDay => 'Working day';

  @override
  String get zeroOrders => '0 orders';

  @override
  String get addOrder => 'Add order';

  @override
  String get logCountOnly => 'Log count only';

  @override
  String get bulkCountTitle => 'Orders count for this day';

  @override
  String get bulkCountHint =>
      'Enter the total count — it is saved without per-order details.';

  @override
  String bulkCountIncludesDetails(int count) {
    return 'Includes $count order(s) already logged with details — the total can\'t be lower.';
  }

  @override
  String get editOrder => 'Edit order';

  @override
  String get deleteOrderTitle => 'Delete order?';

  @override
  String get deleteOrderConfirm =>
      'This order will be removed from the day\'s log.';

  @override
  String get didYouDeliverOrder => 'Did you deliver the order?';

  @override
  String get invalidKm => 'Enter a number greater than zero';

  @override
  String get kmOutLabel => 'Going';

  @override
  String get kmBackLabel => 'Returning';

  @override
  String get kmUnit => 'km';

  @override
  String get noOrdersYet => 'No orders logged yet — add the first one';

  @override
  String get orderAdded => 'Order added';

  @override
  String get orderDeleted => 'Order deleted';

  @override
  String get orderUpdated => 'Changes saved';

  @override
  String get recenter => 'My location';

  @override
  String get openInGoogleMaps => 'Open in Google Maps';

  @override
  String get orderTime => 'Order time';

  @override
  String get ordersLabel => 'Orders';

  @override
  String ordersWithoutDetails(int count) {
    return '+$count orders logged without distance details';
  }

  @override
  String get totalKmLabel => 'Total distance';

  @override
  String get todayKm => 'Today\'s distance';

  @override
  String get weekKmLabel => 'Week distance';

  @override
  String get avgKmPerDay => 'Avg / day';

  @override
  String get chooseTheme => 'Choose theme';

  @override
  String get salarySection => 'Salary';

  @override
  String get orderPriceLabel => 'Price per order (EGP)';

  @override
  String get dailyFixedLabel => 'Daily fixed pay (EGP)';

  @override
  String get weeklySalary => 'Weekly salary';

  @override
  String get attendanceDays => 'Days attended';

  @override
  String get setSalaryHint =>
      'Set the order price and daily fixed pay in Settings to calculate the weekly salary';

  @override
  String get egpUnit => 'EGP';

  @override
  String get orderDetails => 'Order details';

  @override
  String get statusPending => 'Currently scheduled notifications';

  @override
  String get statusToCustomer => 'On the way to customer';

  @override
  String get statusToMart => 'Returning to mart';

  @override
  String get statusCompleted => 'Completed';

  @override
  String get statusReturned => 'Returned';

  @override
  String get statusCancelled => 'Cancelled';

  @override
  String get returnOrder => 'Return order';

  @override
  String get cancelOrder => 'Cancel order';

  @override
  String get returnOrderConfirm =>
      'Return this order? It will count as returned, not delivered, and will not be paid.';

  @override
  String get cancelOrderConfirm =>
      'Cancel this order? It will stay on record as cancelled, and the return trip to the mart will still count.';

  @override
  String get orderReturned => 'Order returned';

  @override
  String get orderCancelled => 'Order cancelled';

  @override
  String get cancelReturnStarted =>
      'Order cancelled — return trip to the mart is running';

  @override
  String get cancelledReturnFinished => 'Arrived at the mart — order cancelled';

  @override
  String get perOrderPricing => 'Per-order pricing';

  @override
  String get perOrderPricingDesc =>
      'Price each order by its time of day instead of a fixed order price and daily pay. Bonuses still apply on top.';

  @override
  String get countReturnedAsNormal => 'Returned/cancelled count as normal';

  @override
  String get countReturnedAsNormalDesc =>
      'Returned and cancelled orders count toward pay like normal orders.';

  @override
  String get addPricePeriod => 'Add price period';

  @override
  String get editPricePeriod => 'Edit price period';

  @override
  String get pricePeriodStart => 'Start';

  @override
  String get pricePeriodEnd => 'End';

  @override
  String get pricePeriodPrice => 'Price';

  @override
  String get pricePeriodInvalid => 'Start and end must be different.';

  @override
  String get pricePeriodOverlap => 'This period overlaps another period.';

  @override
  String get pricePeriodInvalidPrice => 'Price must be 0 or more.';

  @override
  String get startDelivery => 'Start delivery';

  @override
  String get arrivedAtCustomer => 'Arrived at customer';

  @override
  String get arrivedAtMart => 'Arrived at mart';

  @override
  String get orderCompleted => 'Order completed successfully';

  @override
  String get trackingToCustomer => 'Tracking: to customer';

  @override
  String get trackingToMart => 'Tracking: back to mart';

  @override
  String get distanceSoFar => 'Distance so far';

  @override
  String get timeElapsed => 'Time elapsed';

  @override
  String get gpsAccuracyNote =>
      'Distance is calculated automatically via GPS with high accuracy';

  @override
  String get tripBreakdown => 'Trip breakdown';

  @override
  String get pickupTime => 'Pickup time from mart';

  @override
  String get outgoingLeg => 'Outgoing (mart → customer)';

  @override
  String get deliveryTime => 'Delivery time to customer';

  @override
  String get customerArrivalTime => 'Customer arrival time';

  @override
  String get returnLeg => 'Return (customer → mart)';

  @override
  String get martArrivalTime => 'Mart arrival time';

  @override
  String get totalTripTime => 'Total order time';

  @override
  String get totalTripDistance => 'Total order distance';

  @override
  String get locationPermissionRequired =>
      'Location permission is required for tracking';

  @override
  String get pleaseWait => 'Please wait…';

  @override
  String get routeMapTitle => 'Route map';

  @override
  String get martLabel => 'Mart';

  @override
  String get customerLabel => 'Customer';

  @override
  String get outgoingLegShort => 'Outgoing';

  @override
  String get returnLegShort => 'Return';

  @override
  String get noRouteData =>
      'No route data for this order (created before tracking)';

  @override
  String get tapToStartTracking => 'Tap to start GPS tracking';

  @override
  String get weeklyHeatmap => 'Heatmap';

  @override
  String get noHeatmapData =>
      'No route data for this week yet. Track orders with GPS and they will appear here.';

  @override
  String get heatmapHot => 'Most visited';

  @override
  String get heatmapWarm => 'Average';

  @override
  String get heatmapCold => 'Rare';

  @override
  String heatmapSubtitle(int count) {
    return 'Recorded points this week: $count';
  }

  @override
  String get dayOrdersTitle => 'Day\'s orders';

  @override
  String get noOrdersThisDay => 'No orders recorded this day';

  @override
  String get completedOrdersTitle => 'Completed orders';

  @override
  String get noCompletedOrdersThisDay => 'No completed orders this day';

  @override
  String get noTotalOrdersThisDay =>
      'No completed, returned or cancelled orders this day';

  @override
  String get deleteWeekTitle => 'Delete week?';

  @override
  String get deleteWeekBody =>
      'Are you sure? Deletion is permanent — the whole week with all its orders will be removed.';

  @override
  String get liveTripMapTitle => 'Live trip map';

  @override
  String get waitingForGps => 'Waiting for GPS signal…';

  @override
  String get tripNote => 'Note';

  @override
  String get tripNoteHint => 'Write the address or any note…';

  @override
  String get phoneNumber => 'Phone number';

  @override
  String get phoneNumberHint => 'Optional';

  @override
  String get portfolioWebsite => 'Portfolio Website';

  @override
  String get trackingFailedTitle => 'Tracking failed to start';

  @override
  String get returnTrackingFailed =>
      'Outgoing distance was saved, but return tracking failed to start.';

  @override
  String get retry => 'Retry';

  @override
  String get trackingStartFailed => 'Couldn\'t start tracking';

  @override
  String get enterManualKm => 'Enter kilometers manually';

  @override
  String get manualKmLabel => 'Distance (km)';

  @override
  String get manualKmHint => 'e.g. 3.5';

  @override
  String get manualBadge => 'Manual';

  @override
  String get editManualDistance => 'Edit distance manually';

  @override
  String get trackingStoppedTitle => 'Tracking stopped';

  @override
  String get trackingStoppedBody =>
      'Tracking isn\'t running for this order, so kilometers aren\'t being counted. Restart it or enter the distance manually?';

  @override
  String get startTracking => 'Start tracking';

  @override
  String get weekProgress => 'Week progress';

  @override
  String get setWeeklyGoalHint => 'Tap to set your goal';

  @override
  String get viewWeekDetails => 'View week details';

  @override
  String get daySummary => 'Day summary';

  @override
  String get totalDistances => 'Total distances';

  @override
  String get ordersBreakdown => 'Orders breakdown';

  @override
  String get statusInProgress => 'In progress';

  @override
  String get viewFullReport => 'View full report';

  @override
  String get liveTrackingNow => 'Live delivery';

  @override
  String get onWayToCustomer => 'On your way to the customer';

  @override
  String get onWayToMart => 'On your way back to the mart';

  @override
  String get viewDetails => 'View details';

  @override
  String get endOfDayNotif => 'End-of-day notifications';

  @override
  String get weeklyScheduleNotif => 'Weekly schedule reminder';

  @override
  String get splashLoading => 'Loading...';

  @override
  String completedOrdersChip(Object count) {
    return '$count completed orders';
  }

  @override
  String get workSmarterTagline => 'Work Smarter • Deliver Faster';

  @override
  String get deliverFaster => 'Work smarter, deliver faster';

  @override
  String get completedOrdersLabel => 'completed orders';

  @override
  String get statusNotStarted => 'Not started';

  @override
  String get navigate => 'Navigate';

  @override
  String get searchCustomers => 'Search customers';

  @override
  String get searchPhoneHint => 'Type customer phone number';

  @override
  String customerVisits(Object count) {
    return 'Visited this customer $count times';
  }

  @override
  String get customerOrdersTitle => 'Customer orders';

  @override
  String get noCustomersFound => 'No customers with this number';

  @override
  String get typeMoreDigits => 'Type at least 3 digits';

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String get noNotifications => 'No notifications yet';

  @override
  String get markAllRead => 'Mark all as read';

  @override
  String get notificationDismissed => 'Notification dismissed';

  @override
  String get notifOrderCompleted => 'Order completed';

  @override
  String get notifManualKm => 'Manual distance recorded';

  @override
  String get showDetails => 'Show details';

  @override
  String get call => 'Call';

  @override
  String get copyNumber => 'Copy number';

  @override
  String get copied => 'Number copied';

  @override
  String get navigatingNow => 'Navigating now';

  @override
  String get locatingYou => 'Locating you…';

  @override
  String get minute => 'min';

  @override
  String get navRouteFailed => 'Could not calculate the route, try again';

  @override
  String get reroutingNow => 'Recalculating route…';

  @override
  String routeRecommendBoth(Object km, Object min) {
    return 'Recommended: fastest & shortest route ✅ ($km km, $min min)';
  }

  @override
  String routeRecommendShortest(Object km, Object min) {
    return 'Recommended: shortest route ($km km, $min min) — saves fuel ⛽';
  }

  @override
  String get mapModeNorthUp => 'North up';

  @override
  String get mapModeHeadingUp => 'Heading up';

  @override
  String get mapModeOverview => 'Overview';

  @override
  String get mapModeFollowCam => 'Follow cam';

  @override
  String get exactAlarmOffTitle => 'Exact alarms are off';

  @override
  String get exactAlarmOffDesc =>
      'Without the exact-alarm permission, Android may deliver reminders late. Grant it so they arrive right on time.';

  @override
  String get batteryExemptTitle => 'Battery optimization exemption';

  @override
  String get batteryExemptDesc =>
      'Battery saving can delay or even block reminders — especially on Infinix phones. Exempt the app so reminders arrive on time.';

  @override
  String get enableAction => 'Enable';

  @override
  String get testNotificationNow => 'Instant notification test';

  @override
  String get testNotificationScheduled => 'Scheduled test (in 1 minute)';

  @override
  String get testNotificationTitle => 'Notification test';

  @override
  String get testNotificationBody =>
      'Instant notification received — if you can read this, notifications work.';

  @override
  String get testScheduledBody =>
      'The scheduled notification arrived — scheduled reminders work.';

  @override
  String get testScheduledInstructions =>
      'A notification was scheduled for 1 minute from now. Close the app and wait — if it arrives while the app is closed, reminders work.';

  @override
  String get testScheduledFailed =>
      'Couldn\'t schedule the test notification — make sure notifications are allowed, then try again.';

  @override
  String get testScheduledFailedTitle => 'Scheduled test failed';

  @override
  String get technicalReason => 'Technical reason';

  @override
  String get diagnosticsLog => 'Diagnostics log';

  @override
  String get diagnosticsLogTitle => 'Diagnostics log';

  @override
  String get diagnosticsLogEmpty =>
      'No log entries yet — app events and errors will appear here.';

  @override
  String get diagnosticsLogAll => 'All';

  @override
  String get diagnosticsLogCopied => 'Log copied';

  @override
  String get diagnosticsLogCopy => 'Copy all';

  @override
  String get diagnosticsLogShare => 'Share';

  @override
  String get diagnosticsLogClear => 'Clear log';

  @override
  String get diagnosticsLogClearConfirmTitle => 'Clear the diagnostics log?';

  @override
  String get diagnosticsLogClearConfirmBody =>
      'All log entries will be permanently deleted.';

  @override
  String get logCategoryNotifications => 'Notifications';

  @override
  String get logCategoryTracking => 'Tracking';

  @override
  String get logCategoryOrders => 'Orders';

  @override
  String get logCategoryShare => 'Share';

  @override
  String get logCategorySystem => 'System';

  @override
  String get logCategorySettings => 'Settings';

  @override
  String get logLevelInfo => 'Info';

  @override
  String get logLevelWarn => 'Warning';

  @override
  String get logLevelError => 'Error';

  @override
  String get countOnlyOrder => 'Order (count only)';

  @override
  String get addOrderDetailed => 'Order with details';

  @override
  String get addOrderDetailedDesc =>
      'A new order that opens right away — so you can start delivery and track the distance.';

  @override
  String get developerMode => 'Developer Mode';

  @override
  String get developerModeOn => 'On';

  @override
  String get developerModeOff => 'Off';

  @override
  String get developerPasswordTitle => 'Enable Developer Mode';

  @override
  String get developerPasswordHint => 'Enter the password';

  @override
  String get developerPasswordError => 'Incorrect password';

  @override
  String get developerUnlock => 'Unlock';

  @override
  String get developerDisableTitle => 'Turn off Developer Mode?';

  @override
  String get developerDisableBody =>
      'The diagnostics tools (notification tests, diagnostics log and notification status) will be hidden until you unlock again with the password.';

  @override
  String get developerDisable => 'Turn off';

  @override
  String get notificationStatusTitle => 'Notification status';

  @override
  String get statusPermNotifications => 'Notifications permission';

  @override
  String get statusExactAlarm => 'Exact alarm permission';

  @override
  String get statusBattery => 'Battery optimization exemption';

  @override
  String get statusChannel => 'Reminders channel priority';

  @override
  String get statusOk => 'OK';

  @override
  String get statusProblem => 'Problem';

  @override
  String get statusUnknown => 'Unknown';

  @override
  String get weekEarningsSoFar => 'This week\'s earnings so far';

  @override
  String get exportPdfAllWeeks => 'Export all weeks as PDF';

  @override
  String get pdfReportTitle => 'Weeks report';

  @override
  String get pdfGeneratedOn => 'Generated on';

  @override
  String get pdfColDate => 'Date';

  @override
  String get pdfColStatus => 'Status';

  @override
  String get pdfColHours => 'Hours';

  @override
  String get pdfColEarnings => 'Earnings';

  @override
  String get pdfWeekTotals => 'Week total';

  @override
  String get pdfGrandTotals => 'Grand totals';

  @override
  String get pdfNoWeeks => 'No recorded weeks yet';

  @override
  String get pdfFailedTitle => 'PDF generation failed';

  @override
  String get pdfExportScopeTitle => 'Export PDF';

  @override
  String get pdfAllWeeksOption => 'All weeks';

  @override
  String get distanceBonusLabel => 'Distance bonus';

  @override
  String get distanceBonusWeekLabel => 'Distance bonus for this week';

  @override
  String distanceBonusTier(int tier) {
    return 'Bonus tier $tier';
  }

  @override
  String get distanceBonusFromKmTitle => 'Tier starts at (km)';

  @override
  String get distanceBonusAmountTitle => 'Bonus amount (EGP)';

  @override
  String get manualBonusLabel => 'Manual bonus';

  @override
  String get extraBonusLabel => 'Extra bonus';

  @override
  String get extraBonusNone => 'None';

  @override
  String get flatOrderBonusLabel => 'Flat bonus per order';

  @override
  String get flatOrdersBonusLabel => 'Flat order bonuses';

  @override
  String get martLocationLabel => 'Mart location';

  @override
  String get martNotSaved =>
      'Not saved yet — it is learned automatically from your trips';

  @override
  String martObservations(int count) {
    return 'Learned from $count observations';
  }

  @override
  String get martClear => 'Clear location';

  @override
  String get martPickerTitle => 'Set mart location';

  @override
  String get martPickerHint => 'Move the map until the pin is on the mart';

  @override
  String get martPickerConfirm => 'Confirm mart location';

  @override
  String get martPickerUseMyLocation => 'Use my current location';

  @override
  String get martPickerClear => 'Clear mart location';

  @override
  String get martPickerManual => 'Set manually on the map';

  @override
  String get martPickerLocationUnavailable =>
      'Couldn\'t get your current location';

  @override
  String get arrivalAtCustomerTitle => 'Have you arrived at the customer?';

  @override
  String get arrivalAtMartTitle => 'Have you arrived at the mart?';

  @override
  String get arrivalAutoConfirmBody =>
      'Arrival is confirmed automatically in 10 seconds unless you tap No';

  @override
  String get arrivalNo => 'No';

  @override
  String get invalidAmount => 'Enter a valid amount';

  @override
  String get logCategoryReports => 'Reports';

  @override
  String get logCategorySchedule => 'Schedule';

  @override
  String get emailLabel => 'Email';

  @override
  String get yes => 'Yes';

  @override
  String get no => 'No';

  @override
  String get dayHoursSection => 'Day hours';

  @override
  String dayShiftRange(Object end, Object start) {
    return 'Starts $start - ends $end';
  }

  @override
  String workedRemaining(Object remaining, Object worked) {
    return 'Worked ${worked}h - ${remaining}h left';
  }

  @override
  String get hourWorked => 'Worked';

  @override
  String get hourCurrent => 'Current hour';

  @override
  String get hourUpcoming => 'Upcoming';

  @override
  String get hourBreak => 'Break';

  @override
  String get noScheduleForDay => 'No schedule for this day';

  @override
  String registeredBreak(Object minutes) {
    return 'Registered break: $minutes min';
  }

  @override
  String breakHoursCount(Object count) {
    return 'Break: ${count}h';
  }

  @override
  String get timeFormatSection => 'Time format';

  @override
  String get timeFormatSystem => 'Follow device';

  @override
  String get timeFormat24 => '24-hour';

  @override
  String get timeFormat12 => '12-hour';

  @override
  String get confirmDeleteBlock => 'Are you sure you want to delete the block?';

  @override
  String get confirmAddBlock => 'Are you sure you want to add the block?';

  @override
  String get assign => 'Assign';

  @override
  String get assignHourTitle => 'Choose an hour to add';

  @override
  String get blockBreak => 'Break';

  @override
  String get blockRestore => 'Restore';

  @override
  String get blockProtected => 'Protected';

  @override
  String get blockProtectedHasOrders =>
      'This block cannot be deleted because it contains orders';

  @override
  String get softwareUpdateTitle => 'Software Update';

  @override
  String get automaticUpdates => 'Automatic Updates';

  @override
  String get updateAutoCheckTitle => 'Automatic Updates';

  @override
  String get updateAutoCheckDesc =>
      'Check for a new version when DeliveryFlow launches. This only checks — it never downloads or installs anything by itself.';

  @override
  String get updateAutoCheckOn => 'On';

  @override
  String get updateAutoCheckOff => 'Off';

  @override
  String get updateNow => 'Update Now';

  @override
  String get remindMeTonight => 'Remind Me Tonight';

  @override
  String get updateTermsLine =>
      'By updating, you install the latest version of DeliveryFlow.';

  @override
  String get updateChangelogFallback =>
      'This update includes the latest improvements and fixes for DeliveryFlow.';

  @override
  String get updateErrorTitle => 'Update failed';

  @override
  String get updatePermissionTitle => 'Allow app installs';

  @override
  String get updatePermissionBody =>
      'To install an update, allow DeliveryFlow to install apps from this source: open Settings, turn on “Allow from this source” for DeliveryFlow, then come back and tap Update Now again. Android will still ask you to confirm the install with one tap.';

  @override
  String get updateOpenSettings => 'Open settings';

  @override
  String get updateChecking => 'Checking for updates…';

  @override
  String get updateUpToDate => 'You\'re on the latest update';

  @override
  String get updateUpToDateBody =>
      'You already have the latest version of DeliveryFlow.';

  @override
  String get updates => 'Updates';

  @override
  String get currentVersion => 'Current version';

  @override
  String get updateVerifying => 'Verifying…';

  @override
  String updateDownloading(int percent) {
    return 'Downloading… $percent%';
  }

  @override
  String get checkForUpdates => 'Check for updates';

  @override
  String get postUpdateWelcomeTitle =>
      'Anything you need, Maghribi and Abanoub';

  @override
  String get postUpdateWelcomeDone => 'Consider it done';

  @override
  String get settingsGroupAccountWork => 'Account & work';

  @override
  String get settingsGroupDeliveryLocation => 'Delivery & location';

  @override
  String get settingsGroupNotificationsReminders => 'Notifications & reminders';

  @override
  String get settingsGroupAppearanceLanguage => 'Appearance & language';

  @override
  String get settingsGroupSecurityPrivacy => 'Security & privacy';

  @override
  String get settingsGroupDataSync => 'Data & sync';

  @override
  String get settingsGroupSupportDiagnostics => 'Support & diagnostics';

  @override
  String get appSection => 'Application';

  @override
  String get cloudAccountLabel => 'Cloud account';

  @override
  String get managementLabel => 'Management';

  @override
  String get religiousReminders => 'Religious reminders';

  @override
  String get religiousRemindersDesc =>
      'A gentle reminder during your shift; never while on an order or navigating.';

  @override
  String get religiousReminderInterval => 'How often?';

  @override
  String get religiousReminderEvery30 => 'Every 30 minutes';

  @override
  String get religiousReminderEvery60 => 'Every hour';

  @override
  String get religiousReminderEvery120 => 'Every 2 hours';

  @override
  String get religiousReminderContent => 'Reminder type';

  @override
  String get religiousContentSalawat => 'Salawat';

  @override
  String get religiousContentIstighfar => 'Istighfar';

  @override
  String get religiousContentDhikr => 'Dhikr';

  @override
  String get religiousContentHadith => 'Verified-source hadith';

  @override
  String get religiousContentAll => 'All';

  @override
  String get religiousReminderSound => 'Sound';

  @override
  String get religiousReminderVibration => 'Vibration';

  @override
  String get religiousReminderPause => 'Pause';

  @override
  String get religiousReminderPause1h => 'Pause for 1 hour';

  @override
  String get religiousReminderPauseToday => 'Pause until end of day';

  @override
  String get religiousReminderPaused => 'Religious reminders are paused';

  @override
  String get religiousReminderOff => 'Off';

  @override
  String get religiousReminderPauseShift => 'Pause until end of shift';

  @override
  String get religiousReminderDetailTitle => 'Reminder';

  @override
  String get religiousReminderResume => 'Resume reminders';

  @override
  String get archiveNotification => 'Archive';

  @override
  String get holdToDelete => 'Hold to delete';
}
