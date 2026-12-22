# Home Assistant

Home Assistant controls the physical home. boxen doesn't manage its
configuration: automations and YAML are edited in Home Assistant
itself, and this page records what's there and why. Moving that config
into this repo is planned but not started.

## Garage door notifications

The garage door is a cover entity. The `garage_door` alert in
`configuration.yaml` sends the following pushes to the Companion app on
each phone:

- "Garage door is open" as soon as the door opens, then again every 10
  minutes while the door stays open.
- "Garage door closed" when the door closes.

Every push carries the Companion app tag `garage-door`, so each push
replaces the one before it and a phone shows at most one garage door
notification. Each push also carries an Acknowledge button. Tapping
it fires a `mobile_app_notification_action` event with the action
`ACKNOWLEDGE_GARAGE`. The "Acknowledge the garage door alert"
automation catches that event and turns `alert.garage_door` off, which
stops the reminders. The close push still arrives, and the next
opening starts the alert again.

The alert sends the open and close pushes itself, with no separate
automation. With `skip_first: false`, the first push goes out the
moment the door opens, and the [alert integration][alert] sends a
`done_message` whenever a push went out, so every close gets one too.
The messages are fixed text because the alert docs don't say whether
reminders re-render a template.

When the fleet has a shared alert destination, these alerts will go
there too.

[alert]: https://www.home-assistant.io/integrations/alert/

## Known issues

- [Ring sensors stuck on "System software failure"](home-assistant/2026-11-30-ring-system-software-failure.md)
