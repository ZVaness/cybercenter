import copy
from pathlib import Path
import unittest
from configure import configured, selected


class ConfigurationTests(unittest.TestCase):
    def test_linked_desktop_is_preserved_and_all_idle_scopes_change(self):
        desktop = {"Content": {"Choices": [{"Provider": "default", "Files": []}]}}
        root = {"AllSpacesAndDisplays": {"Type": "linked", "Linked": desktop},
                "SystemDefault": {"Type": "linked", "Linked": desktop},
                "Spaces": {"one": {"Desktop": desktop, "Idle": {"old": True}}}, "Displays": {}}
        original = copy.deepcopy(root)
        saver = Path("/Users/example/Library/Screen Savers/Cybercenter.saver")
        result = configured(root, saver)
        self.assertEqual(root, original)
        self.assertTrue(selected(result, saver))
        self.assertEqual(result["AllSpacesAndDisplays"]["Desktop"], desktop)
        self.assertEqual(result["Spaces"]["one"]["Desktop"], desktop)
        self.assertEqual(result["AllSpacesAndDisplays"]["Type"], "individual")


if __name__ == "__main__":
    unittest.main()
