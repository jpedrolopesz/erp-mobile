//
//  Item.swift
//  erp-erpflex
//
//  Created by Joao Pedro Lopes Zamonelo on 17/04/26.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
