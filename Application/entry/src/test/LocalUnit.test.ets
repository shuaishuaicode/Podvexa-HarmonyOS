import { describe, it, expect } from '@ohos/hypium';
import { Continuity } from '../main/ets/protocol/Continuity';
import { Aacp, AacpStream } from '../main/ets/protocol/Aacp';

export default function localUnitTest() {
  describe('PodvexaProtocol', () => {
    it('rejectsTruncatedAdvertisement', 0, () => {
      expect(Continuity.decodeAdvertisement(new Uint8Array([30, 255, 76, 0, 7, 25]), 'test', -60))
        .assertUndefined();
    });
    it('preservesSplitControlReport', 0, () => {
      const stream = new AacpStream();
      const report = Aacp.control(13, 2);
      expect(stream.feed(report.slice(0, 4)).length).assertEqual(0);
      const events = stream.feed(report.slice(4));
      expect(events.length).assertEqual(1);
      expect(events[0].value).assertEqual(2);
    });
    it('doesNotInventBatteryFromMissingComponent', 0, () => {
      const event = Aacp.decode(new Uint8Array([4, 0, 4, 0, 4, 0, 1, 4, 1, 255, 4, 0]));
      expect(event?.batteries[0].level).assertEqual(-1);
    });
  });
}
