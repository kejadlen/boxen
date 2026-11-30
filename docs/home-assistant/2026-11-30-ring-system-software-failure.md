# Ring sensors stuck on "System software failure"

The Ring Z-Wave contact sensors on Home Assistant sometimes show
**Problem: System software failure (with failure code)** on their
System → Software status entity. That label is Z-Wave Notification type 9 (System),
event 4. The sensor sends the event once and never sends an idle, so
the state stays on Problem until someone clears it. The sensor's
open/close entity keeps working.

## What's known

The first occurrence on record was around 2026-11-28:

- Nodes 2 through 5 were still stuck on Problem at 12:03 on
  2026-11-30. Node 6 was clear because it had just been idled by hand,
  so it was probably affected too, which would make it all five Ring
  sensors.
- Z-Wave JS identifies all five as `4SD2SZ-0EN0` on firmware 1.15.0.
- The failure code was lost. The Z-Wave JS driver logged at `info`
  with file logging off, Home Assistant's logs don't go to
  VictoriaLogs, and the node state keeps only the event number, not
  its parameters. The older-style `alarmType` and
  `alarmLevel` values were both 0.
- Ring's Z-Wave technical manual for the Gen 2 contact sensor, which
  would list the notifications it sends, no longer exists at its old
  URL. A [Home Assistant forum thread][forum] asks about the same
  entity and got no answer.

The cause is unknown. Several sensors failing at once suggests a
shared trigger, like a controller or Home Assistant restart, a Z-Wave
JS update, or a quirk in that firmware, rather than one bad sensor.
That's a guess, not a finding.

[forum]: https://community.home-assistant.io/t/ring-z-wave-plus-door-window-contact-sensor-does-this-work-with-ha/115927?page=3

## Capture the code next time

The failure code arrives only as an event parameter. To capture it,
the following must be set up before the next occurrence:

- An automation that saves every System notification as a persistent
  notification. It dumps the whole event, so the code shows up wherever
  it is in the payload:

  ```yaml
  alias: Capture Z-Wave System notifications
  triggers:
    - trigger: event
      event_type: zwave_js_notification
      event_data:
        type: 9
  actions:
    - action: persistent_notification.create
      data:
        title: "Z-Wave System notification"
        message: "{{ trigger.event.data }}"
  ```

- Optionally, the Z-Wave JS driver log at `debug` with file logging
  on, so the raw Notification Report is saved too.

## When it recurs

1. Before clearing anything, note which nodes are on Problem and when
   each entity changed state in its history.
2. Read the failure code from the persistent notification or the
   debug log.
3. Look for anything else that happened at that time, such as a
   restart, an update, or a power or network event.
4. Clear each sensor with its **Idle System Software status** button.
   Clearing changes only Home Assistant's state, not the sensor.

## Read node state from a downloaded log

The log file that the Z-Wave JS integration downloads
(`home-assistant_zwave_js_<timestamp>.log`) starts with a snapshot of
every node, in the `start-listening` result. The snapshot is a Python
`repr` of the JSON, split across lines of about 16 KB, so plain `grep`
and `json.loads` both fail on it. The following script lists each Ring
node's active notifications:

```python
import ast, json, sys

lines = open(sys.argv[1]).read().split("\n")
start = next(i for i, l in enumerate(lines)
             if '"messageId":"start-listening","result"' in l)
buf = lines[start].split("data='", 1)[1]
i = start + 1
while "', extra=" not in buf:
    buf += lines[i]
    i += 1
payload = ast.literal_eval("'" + buf.split("', extra=")[0] + "'")
for node in json.loads(payload)["result"]["state"]["nodes"]:
    if node.get("manufacturerId") != 838:  # Ring.
        continue
    active = [(v["propertyName"], v.get("propertyKeyName"), v["value"])
              for v in node["values"]
              if v["commandClass"] == 113
              and isinstance(v.get("value"), int) and v["value"] != 0]
    print(node["nodeId"], node.get("label"),
          node.get("firmwareVersion"), active)
```
