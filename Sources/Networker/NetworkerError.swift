//
//  Created by Andrew Kuts on 2022-12-02.
//

import Foundation

public enum NetworkerError: Error {

	case noResponse
	case statusCodeError(Int, Data?)

}
