extends RefCounted
## The texts of a module as the core knows them: by number, for it knows no text.
## 0 is no text.

var _texts: Array[String] = [""]
var _numbers: Dictionary[String, int] = {"": 0}


## The number of a text; a new one gets the next.
func number(text: String) -> int:
	if not _numbers.has(text):
		_numbers[text] = _texts.size()
		_texts.append(text)
	return _numbers[text]


## The number of a text that somebody else asks about: -1 when nothing has it.
func known(text: String) -> int:
	return _numbers.get(text, -1)


func text(at: int) -> String:
	return _texts[at]
