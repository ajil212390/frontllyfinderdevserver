import 'dart:convert';
import 'dart:io';

void main() async {
  var httpClient = HttpClient();
  var request = await httpClient.getUrl(Uri.parse('https://179.197.242.241/api/products/'));
  var response = await request.close();
  var responseBody = await response.transform(utf8.decoder).join();
  var data = jsonDecode(responseBody) as List;
  
  for (var product in data) {
    if (product['productname'].toString().toLowerCase().contains('test')) {
      print('Deleting product: ' + product['productname']);
      var delReq = await httpClient.deleteUrl(Uri.parse('https://179.197.242.241/api/products/' + product['productid'].toString() + '/'));
      await delReq.close();
      print('Deleted');
    }
  }
  exit(0);
}
