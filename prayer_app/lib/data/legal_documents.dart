/// The terms and privacy policy shown in the app.
///
/// Fill in [legalOwner] and [legalContact] before release. Every mention in
/// both documents reads from these two values.
library;

const legalOwner = '[Developer name]';
const legalContact = '[Contact email]';
const legalUpdated = '14 November 2026';

class LegalSection {
  const LegalSection(this.heading, this.paragraphs);
  final String heading;
  final List<String> paragraphs;
}

class LegalDocument {
  const LegalDocument({
    required this.title,
    required this.intro,
    required this.sections,
  });
  final String title;
  final String intro;
  final List<LegalSection> sections;
}

const termsAndConditions = LegalDocument(
  title: 'Terms and Conditions',
  intro:
      'These terms are an agreement between you and $legalOwner, the provider '
      'of PrayerApp. By creating an account or using PrayerApp, you agree to '
      'them. If you don’t agree, please don’t use the app.',
  sections: [
    LegalSection('What PrayerApp does', [
      'PrayerApp calculates daily prayer times from your location, rings '
          'alarms at those times, keeps a record of the prayers you confirm, '
          'and can block selected apps until you confirm the current prayer.',
      'PrayerApp is free. We may add, change or remove features at any time.',
    ]),
    LegalSection('Prayer times', [
      'Prayer times are calculated on your phone from your location, the '
          'calculation method and the Asr setting you choose. They are '
          'estimates and can differ from the times your local mosque or '
          'religious authority uses.',
      'PrayerApp is not a religious authority. When in doubt, follow the '
          'times set by your local mosque or scholar.',
    ]),
    LegalSection('Alarms and app blocking', [
      'Alarms and app blocking rely on Android permissions, battery settings '
          'and limits set by your phone’s maker. Android can delay or stop an '
          'alarm, and some apps or playback cannot be blocked or paused. We '
          'cannot promise that every alarm will ring or every app will be '
          'blocked.',
      'The app blocker is a self-help tool you turn on yourself. You can turn '
          'it off in PrayerApp or remove its access in Android Settings at any '
          'time.',
    ]),
    LegalSection('Your account', [
      'You need an account to save your prayer history to our servers. Give '
          'a working email address, keep your password private, and tell us '
          'at $legalContact if you think someone else has used your account.',
      'You are responsible for what happens under your account. One account '
          'is for one person.',
      'You can delete your account at any time in Settings, under Account.',
    ]),
    LegalSection('Acceptable use', [
      'Don’t use PrayerApp to break the law. Don’t try to access another '
          'person’s account or data, overload or disrupt our servers, get '
          'around security limits, or access our service with automated '
          'tools.',
      'We may suspend or delete an account that breaks these rules.',
    ]),
    LegalSection('Ownership', [
      'PrayerApp, its design and its artwork belong to $legalOwner or its '
          'licensors. Open source parts of the app are covered by their own '
          'licences, listed in Settings under About, then Licenses.',
      'Your prayer history belongs to you. You let us store and process it '
          'only to run PrayerApp for you, as described in the Privacy Policy.',
    ]),
    LegalSection('Ending the service', [
      'You can stop using PrayerApp at any time. We may stop offering '
          'PrayerApp or account services. If we do, we will try to tell you '
          'in the app first.',
    ]),
    LegalSection('No warranty', [
      'PrayerApp is provided as it is and as available. To the extent the law '
          'allows, we give no promise that it will be accurate, free of '
          'errors or always available.',
    ]),
    LegalSection('Limits on liability', [
      'To the extent the law allows, $legalOwner is not liable for indirect '
          'or consequential loss, or for loss caused by a missed or late '
          'prayer, a missed alarm, an inaccurate prayer time or an app that '
          'was or was not blocked.',
      'Nothing in these terms limits any liability that cannot be limited '
          'under the law that applies.',
    ]),
    LegalSection('Governing law', [
      'These terms are governed by the laws of Pakistan. The courts of '
          'Pakistan have jurisdiction over any dispute about them.',
    ]),
    LegalSection('Changes to these terms', [
      'We may update these terms. The date at the top shows the latest '
          'version. If a change is significant, we will tell you in the app. '
          'If you keep using PrayerApp after a change, the new terms apply.',
    ]),
    LegalSection('Contact', ['Questions about these terms: $legalContact.']),
  ],
);

const privacyPolicy = LegalDocument(
  title: 'Privacy Policy',
  intro:
      'This policy explains what information PrayerApp uses, where it is '
      'kept and what you can do about it. PrayerApp is provided by '
      '$legalOwner. Contact us at $legalContact.',
  sections: [
    LegalSection('Kept only on your phone', [
      'Location. When you allow location access, PrayerApp reads your '
          'phone’s location to calculate prayer times and find your time zone. '
          'This happens on your phone. Your coordinates are saved on your '
          'phone so prayer times work offline. They are not sent to us.',
      'Alarms and settings. Your alarm settings, the prayers you confirm, '
          'your calculation method and your other settings are saved on your '
          'phone.',
      'App blocking. If you turn on app blocking, PrayerApp uses Android '
          'Accessibility access to see which app is on screen. It uses app and '
          'window identifiers only. It does not read screen text or controls '
          'and does not take screenshots. The apps you choose to block and '
          'blocker activity stay on your phone.',
      'Audio pausing. If you allow Notification Access, PrayerApp pauses media '
          'playing from the apps you chose to block. It does not collect the '
          'content of your notifications.',
      'If Android backup is turned on, Android may include this information '
          'in your phone’s backup to your Google account. Google handles that '
          'backup under its own privacy policy.',
    ]),
    LegalSection('Kept with your account', [
      'Account details. Your email address. If you sign up with a password, '
          'our sign-in provider stores it in a scrambled (hashed) form that we '
          'cannot read. If you sign in with Google, Google shares your email '
          'address and basic profile details, such as your name and profile '
          'picture.',
      'Prayer history. For each prayer: the date, the prayer’s name, the '
          'time you confirmed it, and how quickly you responded or whether '
          'you missed it.',
      'Technical records. Our hosting provider keeps short-term logs, such as '
          'IP addresses and request times, to run and secure the service. '
          'It also records when your account was created and when you last '
          'signed in.',
    ]),
    LegalSection('How we use it', [
      'We use this information to sign you in, save and show your prayer '
          'history on any phone you sign in on, send password reset emails, '
          'and keep the service secure.',
      'We do not sell your information. We do not show ads. PrayerApp does '
          'not include advertising or analytics tools.',
    ]),
    LegalSection('Who else handles it', [
      'Supabase hosts our database and sign-in service and stores the '
          'information kept with your account.',
      'Google handles sign-in if you choose to sign in with Google.',
      'These providers may process information on servers outside Pakistan. '
          'We share information with others only if the law requires it.',
    ]),
    LegalSection('Security', [
      'Information travels between the app and our servers over encrypted '
          'connections. Our database only lets a signed-in account read and '
          'change its own prayer history.',
    ]),
    LegalSection('How long we keep it', [
      'We keep your account details and prayer history until you delete '
          'your account. Information on your phone stays until you clear '
          'PrayerApp’s data or uninstall the app.',
    ]),
    LegalSection('Deleting your account', [
      'Open Settings, go to Account and tap Delete account. This permanently '
          'deletes your account and the prayer history saved to it from our '
          'database, and removes the copy of that history cached on your '
          'phone. Copies in our hosting provider’s backups, if any, are '
          'removed when those backups expire.',
      'If you can’t open the app, email $legalContact from the address on '
          'your account and we will delete it for you.',
    ]),
    LegalSection('Your choices', [
      'You can turn off location, notifications, Accessibility access or '
          'Notification Access in Android Settings at any time. Features '
          'that need that access stop working until you turn it back on.',
      'You can ask us for a copy of the information kept with your account, '
          'or ask us to correct it, by emailing $legalContact.',
    ]),
    LegalSection('Children', [
      'PrayerApp is not meant for children under 13, and we do not knowingly '
          'create accounts for them. If you believe a child under 13 has an '
          'account, email $legalContact and we will delete it.',
    ]),
    LegalSection('Changes to this policy', [
      'We may update this policy. The date at the top shows the latest '
          'version. If a change is significant, we will tell you in the app.',
    ]),
    LegalSection('Contact', [
      'Questions about your privacy or this policy: $legalContact.',
    ]),
  ],
);
