import 'package:flutter_test/flutter_test.dart';
import 'package:naeemsoft_network/features/network/network_subnet_discovery.dart';

void main() {
  test('expands a /30 into only its usable host addresses', () {
    expect(NetworkSubnetDiscovery.expandCidr('192.168.10.0/30'),
        ['192.168.10.1', '192.168.10.2']);
  });

  test('expands a /24 without network or broadcast addresses', () {
    final hosts = NetworkSubnetDiscovery.expandCidr('10.20.30.0/24');
    expect(hosts.length, 254);
    expect(hosts.first, '10.20.30.1');
    expect(hosts.last, '10.20.30.254');
  });

  test('rejects broad, invalid and non-IPv4 ranges', () {
    for (final cidr in ['10.0.0.0/23', '10.0.0.0/31',
      '10.0.0.0/32', 'invalid/24', '2001:db8::/64', '10.0.0.1']) {
      expect(() => NetworkSubnetDiscovery.expandCidr(cidr),
          throwsArgumentError, reason: cidr);
    }
  });
}
