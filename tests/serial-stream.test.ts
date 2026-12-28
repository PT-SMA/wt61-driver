import { expect, test } from 'bun:test'
import { SerialStream } from 'modules'
import type { SerialState } from 'types'

test('a device that is not there: closed with the reason, retried, never thrown', async () => {
  const stream = new SerialStream('/dev/wt61-driver-test-missing', 115200, 20)
  const states: [SerialState, string | undefined][] = []
  stream.event.on('state', (state, reason) => states.push([state, reason]))
  stream.start()
  await Bun.sleep(120)
  await stream.stop()
  expect(stream.state).toBe('closed')
  expect(stream.lastError).toBeString()
  // retried several times, but reported once: the reason did not change
  expect(states.length).toBe(1)
  expect(states[0]![0]).toBe('closed')
})

test('the port really runs at the asked rate, whatever the libc', async () => {
  // a pseudo-terminal keeps the speed it is given, like a UART
  let device = ''
  const shell = Bun.spawn(['sh', '-c', 'tty; exec sleep 10'], {
    terminal: { data: (_, data) => void (device += new TextDecoder().decode(data)) },
  })
  try {
    while (!device.includes('\n')) await Bun.sleep(5)
    device = device.trim()
    for (const baudRate of [115200, 9600]) {
      const stream = new SerialStream(device, baudRate)
      stream.start()
      while (stream.state !== 'open' && !stream.lastError) await Bun.sleep(5)
      const speed = Bun.spawnSync(['stty', '-F', device, 'speed']).stdout.toString().trim()
      await stream.stop()
      expect(stream.lastError).toBeUndefined()
      expect(speed).toBe(String(baudRate))
    }
  } finally {
    shell.kill()
  }
})
